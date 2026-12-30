import Foundation
import Combine
import SwiftUI
import UIKit

@MainActor
final class MeterViewModel: ObservableObject {
    // Sub-services
    let cameraService = CameraMeterService()
    let arService = ARKitRangefinderService()
    let motionService = MotionTiltService()
    let shotLogStore = ShotLogStore()

    // Persisted User Settings
    @Published var selectedProfile: CameraProfile {
        didSet {
            saveJSON(selectedProfile, key: Keys.profile)
            snapDialsToProfile()
        }
    }
    @Published var filmISO: Double {
        didSet { UserDefaults.standard.set(filmISO, forKey: Keys.filmISO) }
    }
    @Published var compensationEV: Double {
        didSet { UserDefaults.standard.set(compensationEV, forKey: Keys.compEV) }
    }
    @Published var calibrationOffsetEV: Double {
        didSet {
            UserDefaults.standard.set(calibrationOffsetEV, forKey: Keys.calibEV)
            cameraService.calibrationOffsetEV = calibrationOffsetEV
            arService.calibrationOffsetEV = calibrationOffsetEV
        }
    }
    @Published var meteringMode: MeteringMode {
        didSet {
            UserDefaults.standard.set(meteringMode.rawValue, forKey: Keys.meteringMode)
            cameraService.meteringMode = meteringMode
        }
    }
    @Published var exposurePriority: ExposurePriority {
        didSet { UserDefaults.standard.set(exposurePriority.rawValue, forKey: Keys.priority) }
    }
    @Published var distanceUnit: DistanceUnit {
        didSet { UserDefaults.standard.set(distanceUnit.rawValue, forKey: Keys.unit) }
    }
    @Published var strictCoC: Bool {
        didSet { UserDefaults.standard.set(strictCoC, forKey: Keys.strictCoC) }
    }
    @Published var cameraHeightMeters: Double {
        didSet { UserDefaults.standard.set(cameraHeightMeters, forKey: Keys.camHeight) }
    }
    @Published var lensCalibration: LensCalibrationCurve {
        didSet { saveJSON(lensCalibration, key: Keys.lensCurve) }
    }
    @Published var enableHaptics: Bool {
        didSet { UserDefaults.standard.set(enableHaptics, forKey: Keys.haptics) }
    }
    @Published var showBrightlineFrame: Bool {
        didSet { UserDefaults.standard.set(showBrightlineFrame, forKey: Keys.brightline) }
    }

    // Active Live State
    @Published var rangefinderMode: RangefinderMode
    @Published var selectedAperture: Double
    @Published var selectedShutterSeconds: Double
    @Published var isExposureLocked = false
    @Published var isDistanceLocked = false
    @Published var lockedReading: ExposureReading?
    @Published var lockedDistance: DistanceReading?
    @Published var meteringPoint = CGPoint(x: 0.5, y: 0.5)

    // Stadiametric Bracket State
    @Published var referencePreset: ReferenceObjectPreset = ReferenceObjectPreset.presets[0] // Head 0.24m default for portraits
    @Published var bracketHeightFraction: Double = 0.26

    // Live Derived Values
    @Published var currentReading: ExposureReading = .placeholder
    @Published var currentDistance: DistanceReading = DistanceReading(
        meters: 1.5,
        source: .autoFocusLens,
        confidence: .uncalibrated,
        uncertaintyMeters: 0.2,
        statusMessage: "請執行 3 點 AF 校準以提升近距大光圈精準度"
    )

    // UI Sheets / Feedback
    @Published var showCalibrationSheet = false
    @Published var showSettingsSheet = false
    @Published var showShotLogSheet = false
    @Published var showLoggedToast = false
    @Published var simulatorEV: Double = 10.5
    @Published var simulatorLensPosition: Double = 0.80

    private var cancellables = Set<AnyCancellable>()
    private var lastNearLimitToastTime: Date = .distantPast
    private let hapticLight = UIImpactFeedbackGenerator(style: .light)
    private let hapticMedium = UIImpactFeedbackGenerator(style: .medium)

    var hasLiDAR: Bool { ARKitRangefinderService.supportsLiDAR }

    var availableRangefinderModes: [RangefinderMode] {
        RangefinderMode.availableModes(hasLiDAR: hasLiDAR)
    }

    var isUsingARKit: Bool {
        rangefinderMode == .arkitPlane || rangefinderMode == .arkitParallax || rangefinderMode == .lidarAuto
    }

    var cocMM: Double {
        strictCoC ? 0.025 : 0.030
    }

    var activeReading: ExposureReading {
        isExposureLocked ? (lockedReading ?? currentReading) : currentReading
    }

    var activeDistance: DistanceReading {
        isDistanceLocked ? (lockedDistance ?? currentDistance) : currentDistance
    }

    var targetFilmEV: Double {
        activeReading.targetEV(forFilmISO: filmISO, compensationEV: compensationEV)
    }

    var matchNeedleDeltaStops: Double {
        OpticalMath.matchNeedleDeltaStops(
            evFilm: targetFilmEV,
            selectedAperture: selectedAperture,
            selectedShutterSeconds: selectedShutterSeconds
        )
    }

    var depthOfField: DepthOfFieldResult {
        OpticalMath.depthOfField(
            focusDistanceMeters: max(0.3, activeDistance.meters),
            focalLengthMM: selectedProfile.focalLengthMM,
            aperture: selectedAperture,
            cocMM: cocMM
        )
    }

    var suggestedBarrelMarkMeters: Double? {
        OpticalMath.nearestBarrelMark(to: activeDistance.meters, marks: selectedProfile.focusMarksMeters)
    }

    var isHandheldShakeWarning: Bool {
        selectedShutterSeconds > selectedProfile.minHandheldShutterSeconds + 0.001
    }

    /// True when wide-open DoF half-span is tighter than estimated distance uncertainty.
    var isFocusToleranceTight: Bool {
        let halfSpan = depthOfField.totalDepthMeters.isInfinite ? 999.0 : depthOfField.totalDepthMeters / 2.0
        let unc = activeDistance.uncertaintyMeters ?? 0.10
        return halfSpan < max(0.08, unc * 1.1)
    }

    private enum Keys {
        static let profile = "rm_profile"
        static let filmISO = "rm_iso"
        static let compEV = "rm_comp_ev"
        static let calibEV = "rm_calib_ev"
        static let meteringMode = "rm_metering_mode"
        static let priority = "rm_priority"
        static let unit = "rm_unit"
        static let strictCoC = "rm_strict_coc"
        static let camHeight = "rm_cam_height"
        static let lensCurve = "rm_lens_curve"
        static let haptics = "rm_haptics"
        static let brightline = "rm_brightline"
    }

    init() {
        let defaults = UserDefaults.standard
        let profile = Self.loadJSON(CameraProfile.self, key: Keys.profile) ?? .rollei35S
        let iso = defaults.object(forKey: Keys.filmISO) as? Double ?? 400
        let comp = defaults.object(forKey: Keys.compEV) as? Double ?? 0.0
        let calib = defaults.object(forKey: Keys.calibEV) as? Double ?? 0.0
        let mMode = MeteringMode(rawValue: defaults.string(forKey: Keys.meteringMode) ?? "") ?? .spot
        let prio = ExposurePriority(rawValue: defaults.string(forKey: Keys.priority) ?? "") ?? .aperturePriority
        let unit = DistanceUnit(rawValue: defaults.string(forKey: Keys.unit) ?? "") ?? .both
        let strict = defaults.object(forKey: Keys.strictCoC) as? Bool ?? true
        let camH = defaults.object(forKey: Keys.camHeight) as? Double ?? 1.55
        let curve = Self.loadJSON(LensCalibrationCurve.self, key: Keys.lensCurve) ?? .defaultPlaceholder
        let haptics = defaults.object(forKey: Keys.haptics) as? Bool ?? true
        let brightline = defaults.object(forKey: Keys.brightline) as? Bool ?? true

        self.selectedProfile = profile
        self.filmISO = iso
        self.compensationEV = comp
        self.calibrationOffsetEV = calib
        self.meteringMode = mMode
        self.exposurePriority = prio
        self.distanceUnit = unit
        self.strictCoC = strict
        self.cameraHeightMeters = camH
        self.lensCalibration = curve
        self.enableHaptics = haptics
        self.showBrightlineFrame = brightline

        self.selectedAperture = profile.maxAperture // Rollei 35 wide-open ready!
        self.selectedShutterSeconds = 1.0 / 125.0
        self.rangefinderMode = ARKitRangefinderService.supportsLiDAR ? .lidarAuto : .autoFocusLens

        cameraService.meteringMode = mMode
        cameraService.calibrationOffsetEV = calib
        arService.calibrationOffsetEV = calib
        arService.activeMode = self.rangefinderMode

        bindServices()
    }

    func onAppear() {
        activatePipeline(for: rangefinderMode)
    }

    func onDisappear() {
        cameraService.stop()
        arService.stop()
        motionService.stop()
    }

    func selectRangefinderMode(_ mode: RangefinderMode) {
        guard mode != rangefinderMode else { return }
        if enableHaptics { hapticLight.impactOccurred() }
        isDistanceLocked = false
        lockedDistance = nil
        rangefinderMode = mode
        arService.activeMode = mode
        activatePipeline(for: mode)
        recomputeDerivedDistance()
    }

    private func activatePipeline(for mode: RangefinderMode) {
        if mode == .arkitPlane || mode == .arkitParallax || mode == .lidarAuto {
            cameraService.stop()
            motionService.stop()
            arService.activeMode = mode
            arService.start()
        } else {
            arService.stop()
            cameraService.requestPermissionAndStart()
            if mode == .tiltGround {
                motionService.start()
            } else {
                motionService.stop()
            }
        }
    }

    func handleTapOnViewfinder(_ normalizedPoint: CGPoint) {
        meteringPoint = normalizedPoint
        if !isUsingARKit {
            cameraService.setMeteringAndFocusPoint(normalizedPoint, lockFocus: rangefinderMode == .autoFocusLens)
            if enableHaptics { hapticLight.impactOccurred() }
        }
    }

    func toggleExposureLock() {
        if enableHaptics { hapticMedium.impactOccurred() }
        isExposureLocked.toggle()
        if isExposureLocked {
            lockedReading = currentReading
        } else {
            lockedReading = nil
        }
        if !isUsingARKit {
            cameraService.setExposureLocked(isExposureLocked)
        }
    }

    func toggleDistanceLock() {
        if enableHaptics { hapticMedium.impactOccurred() }
        if rangefinderMode == .arkitParallax && !isDistanceLocked {
            if arService.parallaxRayA == nil {
                arService.lockParallaxPointA()
                return
            } else if let triangulated = arService.completeParallaxTriangulation() {
                currentDistance = triangulated
                lockedDistance = triangulated
                isDistanceLocked = true
                return
            }
        }

        isDistanceLocked.toggle()
        lockedDistance = isDistanceLocked ? currentDistance : nil
    }

    func triggerRefocusMeasure() {
        if enableHaptics { hapticLight.impactOccurred() }
        if rangefinderMode == .autoFocusLens {
            isDistanceLocked = false
            lockedDistance = nil
            cameraService.triggerFocusSweep()
        } else if rangefinderMode == .arkitParallax {
            toggleDistanceLock()
        }
    }

    func selectAperture(_ aperture: Double) {
        selectedAperture = aperture
        if enableHaptics { hapticLight.impactOccurred() }
        if exposurePriority == .aperturePriority {
            let ideal = OpticalMath.idealShutterSeconds(evFilm: targetFilmEV, aperture: aperture)
            selectedShutterSeconds = OpticalMath.nearestStop(to: ideal, in: selectedProfile.shutterSpeeds)
        }
    }

    func selectShutter(_ shutter: Double) {
        selectedShutterSeconds = shutter
        if enableHaptics { hapticLight.impactOccurred() }
        if exposurePriority == .shutterPriority {
            let ideal = OpticalMath.idealAperture(evFilm: targetFilmEV, shutterSeconds: shutter)
            selectedAperture = OpticalMath.nearestStop(to: ideal, in: selectedProfile.apertures)
        }
    }

    func autoMatchExposure() {
        if exposurePriority == .shutterPriority {
            let ideal = OpticalMath.idealAperture(evFilm: targetFilmEV, shutterSeconds: selectedShutterSeconds)
            selectedAperture = OpticalMath.nearestStop(to: ideal, in: selectedProfile.apertures)
        } else {
            let ideal = OpticalMath.idealShutterSeconds(evFilm: targetFilmEV, aperture: selectedAperture)
            selectedShutterSeconds = OpticalMath.nearestStop(to: ideal, in: selectedProfile.shutterSpeeds)
        }
    }

    func logCurrentShot(note: String = "") {
        let dof = depthOfField
        let entry = ShotLogEntry(
            frameNumber: 0,
            aperture: selectedAperture,
            shutterSeconds: selectedShutterSeconds,
            ev100: activeReading.ev100,
            distanceMeters: activeDistance.meters,
            dofNearMeters: dof.nearLimitMeters,
            dofFarMeters: dof.farLimitMeters,
            rangefinderSource: activeDistance.source,
            meteringMode: meteringMode,
            compensationEV: compensationEV,
            note: note
        )
        shotLogStore.addEntry(entry)
        if enableHaptics { hapticMedium.impactOccurred() }
        withAnimation(.easeInOut(duration: 0.2)) {
            showLoggedToast = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeInOut(duration: 0.25)) {
                showLoggedToast = false
            }
        }
    }

    func applyNewCalibrationCurve(_ curve: LensCalibrationCurve) {
        lensCalibration = curve
        recomputeDerivedDistance()
    }

    private func snapDialsToProfile() {
        selectedAperture = OpticalMath.nearestStop(to: selectedAperture, in: selectedProfile.apertures)
        selectedShutterSeconds = OpticalMath.nearestStop(to: selectedShutterSeconds, in: selectedProfile.shutterSpeeds)
    }

    private func bindServices() {
        // AVFoundation exposure reading
        cameraService.$latestReading
            .receive(on: RunLoop.main)
            .sink { [weak self] reading in
                guard let self, !self.isUsingARKit, !self.cameraService.isUsingSimulatorFallback else { return }
                self.currentReading = reading
                if !self.isExposureLocked && self.exposurePriority != .manual {
                    self.autoMatchExposure()
                }
            }
            .store(in: &cancellables)

        // ARKit exposure reading fallback
        arService.$latestEV100
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] ev in
                guard let self, self.isUsingARKit else { return }
                self.currentReading = ExposureReading(
                    ev100: ev,
                    rawShutterSeconds: 1.0 / 125.0,
                    rawISO: 100,
                    rawAperture: 1.6,
                    meteringDeltaEV: 0,
                    timestamp: Date()
                )
                if !self.isExposureLocked && self.exposurePriority != .manual {
                    self.autoMatchExposure()
                }
            }
            .store(in: &cancellables)

        // AF lensPosition updates
        cameraService.$lensPosition
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.rangefinderMode == .autoFocusLens else { return }
                self.recomputeDerivedDistance()
            }
            .store(in: &cancellables)

        // ARKit distance updates
        arService.$latestDistance
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] dist in
                guard let self, self.isUsingARKit, !self.isDistanceLocked else { return }
                self.currentDistance = dist
            }
            .store(in: &cancellables)

        // CoreMotion tilt updates
        motionService.$downwardPitchDegrees
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.rangefinderMode == .tiltGround, !self.isDistanceLocked else { return }
                self.recomputeDerivedDistance()
            }
            .store(in: &cancellables)

        // Stadiametric changes
        Publishers.CombineLatest($referencePreset, $bracketHeightFraction)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                guard let self, self.rangefinderMode == .stadiametric, !self.isDistanceLocked else { return }
                self.recomputeDerivedDistance()
            }
            .store(in: &cancellables)

        // Simulator controls
        $simulatorEV
            .receive(on: RunLoop.main)
            .sink { [weak self] ev in
                guard let self, self.cameraService.isUsingSimulatorFallback else { return }
                self.currentReading = ExposureReading(
                    ev100: ev,
                    rawShutterSeconds: 1.0 / 250.0,
                    rawISO: 100,
                    rawAperture: 1.6,
                    meteringDeltaEV: 0,
                    timestamp: Date()
                )
                if !self.isExposureLocked && self.exposurePriority != .manual {
                    self.autoMatchExposure()
                }
            }
            .store(in: &cancellables)

        $simulatorLensPosition
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.cameraService.isUsingSimulatorFallback, self.rangefinderMode == .autoFocusLens else { return }
                self.recomputeDerivedDistance()
            }
            .store(in: &cancellables)
    }

    func recomputeDerivedDistance() {
        guard !isDistanceLocked else { return }

        switch rangefinderMode {
        case .autoFocusLens:
            let pos = cameraService.isUsingSimulatorFallback ? simulatorLensPosition : cameraService.lensPosition
            let curve = lensCalibration.isUserCalibrated ? lensCalibration : .defaultPlaceholder
            let result = OpticalMath.distanceFromLensPosition(pos, curve: curve)
            currentDistance = DistanceReading(
                meters: result.meters,
                source: .autoFocusLens,
                confidence: result.confidence,
                uncertaintyMeters: result.uncertainty,
                statusMessage: lensCalibration.isUserCalibrated
                    ? String(format: "AF 位置 %.2f · R² %.2f", pos, lensCalibration.rSquared)
                    : "尚未校準（點擊右上方校準）"
            )

        case .tiltGround:
            let pitch = motionService.downwardPitchDegrees
            if let dist = OpticalMath.distanceFromGroundTilt(cameraHeightMeters: cameraHeightMeters, downwardPitchDegrees: pitch) {
                currentDistance = DistanceReading(
                    meters: dist,
                    source: .tiltGround,
                    confidence: pitch >= 8 && pitch <= 55 ? .medium : .low,
                    uncertaintyMeters: max(0.12, dist * 0.12),
                    statusMessage: String(format: "俯角 %.1f° · 機高 %.2fm", pitch, cameraHeightMeters)
                )
            } else {
                currentDistance = DistanceReading(
                    meters: 30.0,
                    source: .tiltGround,
                    confidence: .low,
                    uncertaintyMeters: 10.0,
                    statusMessage: "請將準星向下對準被攝體與地面交界"
                )
            }

        case .stadiametric:
            let vFOV = cameraService.verticalFOVDegrees
            if let dist = OpticalMath.distanceFromStadiametricBracket(
                realHeightMeters: referencePreset.heightMeters,
                frameHeightFraction: bracketHeightFraction,
                verticalFOVDegrees: vFOV
            ) {
                currentDistance = DistanceReading(
                    meters: dist,
                    source: .stadiametric,
                    confidence: .medium,
                    uncertaintyMeters: max(0.08, dist * 0.10),
                    statusMessage: String(format: "%@ (%.2fm) · 框高 %.0f%%", referencePreset.name, referencePreset.heightMeters, bracketHeightFraction * 100)
                )
            }

        case .arkitPlane, .arkitParallax, .lidarAuto:
            if let latest = arService.latestDistance {
                currentDistance = latest
            }
        }
    }

    private func saveJSON<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
