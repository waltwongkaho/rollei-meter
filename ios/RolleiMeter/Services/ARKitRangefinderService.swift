import Foundation
import ARKit
import Combine
import QuartzCore
import simd

/// ARKit World-Tracking rangefinder designed for non-LiDAR iPhones (e.g., base iPhone 18).
/// Provides:
///   1) Continuous plane / estimated-plane raycasting (no LiDAR required)
///   2) Two-point ray-ray parallax triangulation using ARKit VIO baseline tracking
///   3) Automatic LiDAR scene depth enhancement when run on a Pro device
///   4) Live exposure EV estimation from `ARFrame.camera` so metering stays active in AR mode
final class ARKitRangefinderService: NSObject, ObservableObject, ARSessionDelegate {
    let session = ARSession()

    @Published private(set) var isRunning = false
    @Published private(set) var trackingHint: String = "緩慢移動手機以建立平面參考"
    @Published private(set) var latestDistance: DistanceReading?
    @Published private(set) var latestEV100: Double?
    @Published private(set) var parallaxRayA: (origin: SIMD3<Float>, direction: SIMD3<Float>)?
    @Published private(set) var parallaxBaselineMeters: Double = 0.0

    var activeMode: RangefinderMode = .arkitPlane
    var calibrationOffsetEV: Double = 0.0

    static var supportsLiDAR: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
        #endif
    }

    private var lastUpdateTime: CFTimeInterval = 0

    override init() {
        super.init()
        session.delegate = self
    }

    func start() {
        #if targetEnvironment(simulator)
        isRunning = true
        trackingHint = "模擬器模式（實機將使用 ARKit 視覺慣性測距）"
        return
        #else
        guard ARWorldTrackingConfiguration.isSupported else {
            trackingHint = "此裝置不支援 ARKit World Tracking"
            return
        }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.isAutoFocusEnabled = true

        if Self.supportsLiDAR && activeMode == .lidarAuto {
            config.frameSemantics.insert(.sceneDepth)
        }

        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        isRunning = true
        #endif
    }

    func stop() {
        #if !targetEnvironment(simulator)
        session.pause()
        #endif
        isRunning = false
        clearParallaxAnchor()
    }

    /// Locks the first sightline ray (Point A) for two-point parallax triangulation.
    func lockParallaxPointA() {
        guard let frame = session.currentFrame else { return }
        let ray = centerRay(from: frame.camera)
        parallaxRayA = ray
        parallaxBaselineMeters = 0
        trackingHint = "已鎖定 A 點，請橫移約 15–25cm 後再次點擊"
    }

    /// Locks the second sightline ray (Point B) and triangulates the subject distance.
    func completeParallaxTriangulation() -> DistanceReading? {
        guard let rayA = parallaxRayA, let frame = session.currentFrame else { return nil }
        let rayB = centerRay(from: frame.camera)
        guard let result = OpticalMath.triangulateTwoRays(
            originA: rayA.origin,
            directionA: rayA.direction,
            originB: rayB.origin,
            directionB: rayB.direction
        ) else {
            trackingHint = "基線過短或視線平行，請再橫移一點重試"
            return nil
        }

        let confidence: DistanceConfidence
        if result.baselineMeters >= 0.18 && result.skewErrorMeters < 0.08 {
            confidence = .high
        } else if result.skewErrorMeters < 0.25 {
            confidence = .medium
        } else {
            confidence = .low
        }

        let reading = DistanceReading(
            meters: result.distanceFromB,
            source: .arkitParallax,
            confidence: confidence,
            uncertaintyMeters: max(0.05, result.skewErrorMeters),
            statusMessage: String(format: "基線 %.0fcm · 誤差 %.0fcm", result.baselineMeters * 100, result.skewErrorMeters * 100)
        )
        latestDistance = reading
        parallaxRayA = nil
        parallaxBaselineMeters = result.baselineMeters
        trackingHint = "視差三角測距完成"
        return reading
    }

    func clearParallaxAnchor() {
        parallaxRayA = nil
        parallaxBaselineMeters = 0
    }

    private func centerRay(from camera: ARCamera) -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let t = camera.transform
        let origin = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
        // ARCamera forward vector is -Z in camera local space.
        let forward = -SIMD3<Float>(t.columns.2.x, t.columns.2.y, t.columns.2.z)
        return (origin, simd_normalize(forward))
    }

    // MARK: - ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let now = CACurrentMediaTime()
        guard now - lastUpdateTime >= 0.1 else { return }
        lastUpdateTime = now

        // Keep light metering alive from ARKit camera exposure.
        let exposureSec = frame.camera.exposureDuration
        if exposureSec > 0 {
            // Estimate nominal EV100 (typical base iPhone main camera f/1.6, normalized offset).
            let ev = OpticalMath.computeEV100(
                aperture: 1.6,
                shutterSeconds: exposureSec,
                iso: 100.0,
                calibrationOffsetEV: calibrationOffsetEV - Double(frame.camera.exposureOffset)
            )
            DispatchQueue.main.async {
                self.latestEV100 = ev
            }
        }

        // Update tracking status hint.
        let hint: String
        switch frame.camera.trackingState {
        case .normal:
            hint = activeMode == .arkitParallax
                ? (parallaxRayA == nil ? "對準主體點擊鎖定 A 點" : "橫移 15–25cm 對準同一點完成 B 點")
                : "將準星對準主體或腳底平面"
        case .limited(.initializing):
            hint = "正在初始化視覺追蹤..."
        case .limited(.insufficientFeatures):
            hint = "畫面特徵不足，可改用「AF」或「傾角」測距"
        case .limited(.excessiveMotion):
            hint = "移動過快，請放慢手機"
        case .limited(.relocalizing):
            hint = "正在重新定位..."
        case .notAvailable:
            hint = "AR 追蹤暫不可用"
        @unknown default:
            hint = ""
        }

        if let rayA = parallaxRayA {
            let currentOrigin = centerRay(from: frame.camera).origin
            let baseline = Double(simd_length(currentOrigin - rayA.origin))
            DispatchQueue.main.async {
                self.parallaxBaselineMeters = baseline
            }
        }

        var distanceResult: DistanceReading?

        if activeMode == .lidarAuto, let depthMap = frame.sceneDepth?.depthMap {
            distanceResult = sampleCenterLiDARDepth(depthMap)
        } else if activeMode == .arkitPlane {
            distanceResult = performCenterRaycast(in: session, frame: frame)
        }

        DispatchQueue.main.async {
            self.trackingHint = hint
            if let distanceResult {
                self.latestDistance = distanceResult
            }
        }
    }

    private func performCenterRaycast(in session: ARSession, frame: ARFrame) -> DistanceReading? {
        // Screen center in normalized coordinates.
        let center = CGPoint(x: 0.5, y: 0.5)
        let preferredTargets: [ARRaycastQuery.Target] = [.existingPlaneGeometry, .estimatedPlane]

        for target in preferredTargets {
            if let query = frame.raycastQuery(from: center, allowing: target, alignment: .any),
               let result = session.raycast(query).first {
                let camPos = SIMD3<Float>(
                    frame.camera.transform.columns.3.x,
                    frame.camera.transform.columns.3.y,
                    frame.camera.transform.columns.3.z
                )
                let hitPos = SIMD3<Float>(
                    result.worldTransform.columns.3.x,
                    result.worldTransform.columns.3.y,
                    result.worldTransform.columns.3.z
                )
                let dist = Double(simd_length(hitPos - camPos))
                let isExisting = target == .existingPlaneGeometry
                return DistanceReading(
                    meters: dist,
                    source: .arkitPlane,
                    confidence: isExisting ? .high : .medium,
                    uncertaintyMeters: isExisting ? 0.04 : 0.14,
                    statusMessage: isExisting ? "已鎖定實體平面" : "估算平面"
                )
            }
        }

        // Fallback: use nearest center-region raw feature point depth.
        if let rawPoints = frame.rawFeaturePoints?.points, !rawPoints.isEmpty {
            let ray = centerRay(from: frame.camera)
            var candidates: [Float] = []
            for p in rawPoints {
                let v = p - ray.origin
                let proj = simd_dot(v, ray.direction)
                guard proj > 0.3 && proj < 12.0 else { continue }
                let perp = simd_length(v - proj * ray.direction)
                if perp / proj < 0.08 { // within ~4.5° cone
                    candidates.append(proj)
                }
            }
            if !candidates.isEmpty {
                candidates.sort()
                let median = Double(candidates[candidates.count / 2])
                return DistanceReading(
                    meters: median,
                    source: .arkitPlane,
                    confidence: candidates.count >= 5 ? .medium : .low,
                    uncertaintyMeters: 0.25,
                    statusMessage: "特徵點雲 (\(candidates.count) 點)"
                )
            }
        }

        return nil
    }

    private func sampleCenterLiDARDepth(_ depthMap: CVPixelBuffer) -> DistanceReading? {
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }

        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        let stride = CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float32>.size
        guard let ptr = CVPixelBufferGetBaseAddress(depthMap)?.assumingMemoryBound(to: Float32.self) else {
            return nil
        }

        let cx = width / 2
        let cy = height / 2
        var samples: [Float] = []
        for dy in -2...2 {
            for dx in -2...2 {
                let x = min(max(cx + dx, 0), width - 1)
                let y = min(max(cy + dy, 0), height - 1)
                let val = ptr[y * stride + x]
                if val.isFinite && val > 0.2 && val < 8.0 {
                    samples.append(val)
                }
            }
        }
        guard !samples.isEmpty else { return nil }
        samples.sort()
        let median = Double(samples[samples.count / 2])
        return DistanceReading(
            meters: median,
            source: .lidarAuto,
            confidence: .high,
            uncertaintyMeters: 0.02,
            statusMessage: "LiDAR 即時深度"
        )
    }
}
