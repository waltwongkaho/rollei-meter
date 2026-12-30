import Foundation
import AVFoundation
import CoreVideo
import Combine
import QuartzCore
import UIKit

/// Manages AVFoundation camera capture for calibrated EV metering, tap-to-spot metering,
/// and continuous `lensPosition` observation on non-LiDAR iPhones.
final class CameraMeterService: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published private(set) var isRunning = false
    @Published private(set) var permissionDenied = false
    @Published private(set) var isUsingSimulatorFallback = false

    @Published private(set) var latestReading = ExposureReading.placeholder
    @Published private(set) var lensPosition: Double = 0.85
    @Published private(set) var isAdjustingFocus = false
    @Published private(set) var isAdjustingExposure = false
    @Published private(set) var verticalFOVDegrees: Double = 60.0
    @Published private(set) var horizontalFOVDegrees: Double = 46.0

    var meteringMode: MeteringMode = .spot
    var calibrationOffsetEV: Double = 0.0
    /// Normalized point `(0...1, 0...1)` in portrait preview coordinates.
    var meteringPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)

    private var videoDevice: AVCaptureDevice?
    private let sessionQueue = DispatchQueue(label: "com.rolleimeter.camera.session")
    private let videoOutputQueue = DispatchQueue(label: "com.rolleimeter.camera.video")
    private var observations: [NSKeyValueObservation] = []
    private var lastLumaUpdateTime: CFTimeInterval = 0
    private var smoothedSpotDeltaEV: Double = 0
    private var smoothedEV100: Double = 11.0
    private var isConfigured = false

    override init() {
        super.init()
        #if targetEnvironment(simulator)
        isUsingSimulatorFallback = true
        #endif
    }

    func requestPermissionAndStart() {
        #if targetEnvironment(simulator)
        isRunning = true
        isUsingSimulatorFallback = true
        return
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureAndStart()
                    } else {
                        self?.permissionDenied = true
                    }
                }
            }
        default:
            DispatchQueue.main.async {
                self.permissionDenied = true
            }
        }
        #endif
    }

    func start() {
        #if targetEnvironment(simulator)
        isRunning = true
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession()
            }
            guard self.isConfigured, !self.session.isRunning else { return }
            self.session.startRunning()
            DispatchQueue.main.async {
                self.isRunning = true
            }
        }
        #endif
    }

    func stop() {
        #if targetEnvironment(simulator)
        isRunning = false
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
        #endif
    }

    func setMeteringAndFocusPoint(_ normalizedPoint: CGPoint, lockFocus: Bool = false) {
        let clamped = CGPoint(
            x: min(max(normalizedPoint.x, 0.05), 0.95),
            y: min(max(normalizedPoint.y, 0.05), 0.95)
        )
        meteringPoint = clamped

        #if !targetEnvironment(simulator)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            // Portrait view coordinates -> landscape-right sensor coordinates.
            let devicePoint = CGPoint(x: clamped.y, y: 1.0 - clamped.x)
            do {
                try device.lockForConfiguration()
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .continuousAutoExposure
                }
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = lockFocus ? .autoFocus : .continuousAutoFocus
                }
                device.unlockForConfiguration()
            } catch {
                // Ignore transient configuration lock failures.
            }
        }
        #endif
    }

    func setExposureLocked(_ locked: Bool) {
        #if !targetEnvironment(simulator)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                if locked {
                    if device.isExposureModeSupported(.locked) {
                        device.exposureMode = .locked
                    }
                } else {
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()
            } catch {}
        }
        #endif
    }

    /// Triggers a single crisp autofocus sweep at the reticle point (ideal for AF rangefinding).
    func triggerFocusSweep() {
        setMeteringAndFocusPoint(meteringPoint, lockFocus: true)
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession()
            }
            guard self.isConfigured else { return }
            if !self.session.isRunning {
                self.session.startRunning()
                DispatchQueue.main.async {
                    self.isRunning = true
                }
            }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }

        session.addInput(input)
        videoDevice = device

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: videoOutputQueue)

        if session.canAddOutput(output) {
            session.addOutput(output)
        }

        // Configure continuous autofocus & exposure optimized for still metering.
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isSmoothAutoFocusSupported {
                device.isSmoothAutoFocusEnabled = false // faster snap for rangefinding
            }
            device.unlockForConfiguration()
        } catch {}

        session.commitConfiguration()
        isConfigured = true
        updateFOV(from: device)
        attachObservers(to: device)
    }

    private func updateFOV(from device: AVCaptureDevice) {
        let dims = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        // `videoFieldOfView` is horizontal in native landscape orientation -> vertical in portrait!
        let landscapeHFOV = Double(device.activeFormat.videoFieldOfView)
        let aspect = dims.width > 0 ? Double(dims.height) / Double(dims.width) : 0.75
        let portraitVFOV = max(25.0, min(100.0, landscapeHFOV))
        let halfHFOV = atan(tan(portraitVFOV * .pi / 360.0) * aspect) * 360.0 / .pi
        DispatchQueue.main.async {
            self.verticalFOVDegrees = portraitVFOV
            self.horizontalFOVDegrees = halfHFOV
        }
    }

    private func attachObservers(to device: AVCaptureDevice) {
        observations.removeAll()

        observations.append(device.observe(\.lensPosition, options: [.new]) { [weak self] dev, _ in
            let pos = Double(dev.lensPosition)
            DispatchQueue.main.async {
                self?.lensPosition = pos
            }
        })

        observations.append(device.observe(\.isAdjustingFocus, options: [.new]) { [weak self] dev, _ in
            let adjusting = dev.isAdjustingFocus
            DispatchQueue.main.async {
                self?.isAdjustingFocus = adjusting
            }
        })

        observations.append(device.observe(\.isAdjustingExposure, options: [.new]) { [weak self] dev, _ in
            let adjusting = dev.isAdjustingExposure
            DispatchQueue.main.async {
                self?.isAdjustingExposure = adjusting
            }
        })
    }

    deinit {
        observations.removeAll()
    }
}

extension CameraMeterService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CACurrentMediaTime()
        guard now - lastLumaUpdateTime >= 0.08, let device = videoDevice else { return }
        lastLumaUpdateTime = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let deltaEV = computeLumaDeltaEV(pixelBuffer: pixelBuffer)

        let shutter = CMTimeGetSeconds(device.exposureDuration)
        let iso = Double(device.iso)
        let aperture = Double(device.lensAperture)

        let baseEV = OpticalMath.computeEV100(
            aperture: aperture,
            shutterSeconds: shutter,
            iso: iso,
            calibrationOffsetEV: calibrationOffsetEV
        )

        smoothedSpotDeltaEV = smoothedSpotDeltaEV * 0.65 + deltaEV * 0.35
        let adjustedEV = baseEV + (meteringMode == .matrix ? 0.0 : smoothedSpotDeltaEV)
        smoothedEV100 = smoothedEV100 * 0.6 + adjustedEV * 0.4

        let reading = ExposureReading(
            ev100: smoothedEV100,
            rawShutterSeconds: shutter,
            rawISO: iso,
            rawAperture: aperture,
            meteringDeltaEV: meteringMode == .matrix ? 0.0 : smoothedSpotDeltaEV,
            timestamp: Date()
        )

        DispatchQueue.main.async { [weak self] in
            self?.latestReading = reading
        }
    }

    private func computeLumaDeltaEV(pixelBuffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let baseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return 0 }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)

        // Map portrait metering point back into native landscape sensor buffer.
        let cx = Int(min(max(meteringPoint.y, 0.05), 0.95) * Double(width))
        let cy = Int(min(max(1.0 - meteringPoint.x, 0.05), 0.95) * Double(height))
        let radius = meteringMode == .spot ? max(10, min(width, height) / 28) : max(24, min(width, height) / 6)

        var frameSum = 0.0
        var frameCount = 0
        var spotSum = 0.0
        var spotCount = 0

        let step = 8
        for y in Swift.stride(from: 0, to: height, by: step) {
            let row = y * stride
            let dy = y - cy
            for x in Swift.stride(from: 0, to: width, by: step) {
                let yVal = Double(buffer[row + x]) / 255.0
                // Approximate gamma 2.2 -> linear luminance.
                let linear = pow(yVal, 2.2)
                frameSum += linear
                frameCount += 1

                let dx = x - cx
                if abs(dx) <= radius && abs(dy) <= radius {
                    spotSum += linear
                    spotCount += 1
                }
            }
        }

        guard frameCount > 0, spotCount > 0 else { return 0 }
        return OpticalMath.spotLumaDeltaEV(
            spotMeanLuma: spotSum / Double(spotCount),
            frameMeanLuma: frameSum / Double(frameCount)
        )
    }
}
