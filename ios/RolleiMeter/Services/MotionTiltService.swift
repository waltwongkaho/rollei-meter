import Foundation
import CoreMotion
import Combine

/// Uses device IMU (gyroscope + accelerometer fused attitude) to measure downward pitch angle
/// for flat ground-plane rangefinding: `distance = cameraHeight / tan(downwardPitchDegrees)`.
/// Extremely reliable in low light when ARKit or autofocus struggle.
final class MotionTiltService: ObservableObject {
    private let motionManager = CMMotionManager()

    @Published private(set) var downwardPitchDegrees: Double = 0.0
    @Published private(set) var rollDegrees: Double = 0.0
    @Published private(set) var isActive = false

    private var smoothedPitch: Double = 0.0

    func start() {
        #if targetEnvironment(simulator)
        isActive = true
        downwardPitchDegrees = 24.5
        rollDegrees = 0.0
        return
        #else
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            // In upright portrait orientation, gravity.z is negative when tilting camera DOWN toward floor.
            let gz = max(-1.0, min(1.0, motion.gravity.z))
            // angle below horizon: when vertical upright (gz = 0) -> 0°, pointing straight down (gz = -1) -> 90°.
            let rawDownwardDeg = asin(-gz) * 180.0 / .pi
            self.smoothedPitch = self.smoothedPitch * 0.75 + rawDownwardDeg * 0.25
            self.downwardPitchDegrees = self.smoothedPitch
            self.rollDegrees = atan2(motion.gravity.x, -motion.gravity.y) * 180.0 / .pi
        }
        isActive = true
        #endif
    }

    func stop() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        isActive = false
    }
}
