import Foundation

/// Rangefinding strategies tailored for non-LiDAR iPhones (e.g., base iPhone 18).
/// LiDAR scene depth is included strictly as an automatic bonus if run on a Pro model.
enum RangefinderMode: String, CaseIterable, Codable, Identifiable {
    case autoFocusLens = "af_lens"
    case arkitPlane = "arkit_plane"
    case arkitParallax = "arkit_parallax"
    case tiltGround = "tilt_ground"
    case stadiametric = "stadiametric"
    case lidarAuto = "lidar"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .autoFocusLens: return "AF 鏡片測距"
        case .arkitPlane: return "AR 平面測距"
        case .arkitParallax: return "雙點視差測距"
        case .tiltGround: return "傾角地面測距"
        case .stadiametric: return "比例尺測距"
        case .lidarAuto: return "LiDAR 深度"
        }
    }

    var shortLabel: String {
        switch self {
        case .autoFocusLens: return "AF"
        case .arkitPlane: return "AR"
        case .arkitParallax: return "視差"
        case .tiltGround: return "傾角"
        case .stadiametric: return "比例"
        case .lidarAuto: return "LiDAR"
        }
    }

    var systemImage: String {
        switch self {
        case .autoFocusLens: return "camera.metering.center.weighted"
        case .arkitPlane: return "arkit"
        case .arkitParallax: return "triangle"
        case .tiltGround: return "angle"
        case .stadiametric: return "arrow.up.and.down.and.sparkles"
        case .lidarAuto: return "dot.radiowaves.left.and.right"
        }
    }

    var bestRangeHint: String {
        switch self {
        case .autoFocusLens: return "最佳 0.9–3.5m（需一次性 3 點校準）"
        case .arkitPlane: return "最佳 0.9–6m（適合地面／牆面／桌面）"
        case .arkitParallax: return "最佳 1.0–10m（水平移動 ~20cm 雙點鎖定）"
        case .tiltGround: return "最佳 1.5–15m（暗處有效，對準被攝體腳底）"
        case .stadiametric: return "任意距離（拉齊已知高度如人頭／成人／門框）"
        case .lidarAuto: return "0.5–5m（僅 Pro 機型硬體支援）"
        }
    }

    static func availableModes(hasLiDAR: Bool) -> [RangefinderMode] {
        if hasLiDAR {
            return [.lidarAuto, .autoFocusLens, .arkitPlane, .arkitParallax, .tiltGround, .stadiametric]
        }
        return [.autoFocusLens, .arkitPlane, .arkitParallax, .tiltGround, .stadiametric]
    }
}

enum DistanceConfidence: String, Codable, Equatable {
    case high
    case medium
    case low
    case uncalibrated

    var label: String {
        switch self {
        case .high: return "高精準度"
        case .medium: return "中等"
        case .low: return "參考值"
        case .uncalibrated: return "未校準"
        }
    }
}

struct DistanceReading: Equatable {
    var meters: Double
    var source: RangefinderMode
    var confidence: DistanceConfidence
    /// Estimated ± uncertainty in meters for wide-open DoF safety feedback.
    var uncertaintyMeters: Double?
    var statusMessage: String?

    var isWithinRolleiCloseLimit: Bool {
        meters < 0.9
    }

    var feet: Double {
        meters * 3.2808399
    }

    func formatted(unit: DistanceUnit) -> String {
        let clamped = max(0.0, meters)
        if clamped >= 50 {
            return "∞"
        }
        switch unit {
        case .meters:
            return clamped < 10 ? String(format: "%.2f m", clamped) : String(format: "%.1f m", clamped)
        case .feet:
            let ft = clamped * 3.2808399
            return ft < 10 ? String(format: "%.1f ft", ft) : String(format: "%.0f ft", ft)
        case .both:
            let mStr = clamped < 10 ? String(format: "%.2fm", clamped) : String(format: "%.1fm", clamped)
            let ft = clamped * 3.2808399
            let ftStr = ft < 10 ? String(format: "%.1fft", ft) : String(format: "%.0fft", ft)
            return "\(mStr) · \(ftStr)"
        }
    }
}

struct LensCalibrationSample: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var distanceMeters: Double
    var lensPosition: Double
}

/// Maps `AVCaptureDevice.lensPosition` (0...1) to physical distance via linear inverse-distance model:
/// `1 / distance = slope * lensPosition + intercept`
struct LensCalibrationCurve: Codable, Equatable {
    var samples: [LensCalibrationSample]
    var slope: Double
    var intercept: Double
    /// Coefficient of determination (0...1) indicating calibration quality.
    var rSquared: Double
    var calibratedAt: Date
    var deviceModel: String

    /// Reasonable default starting hint for a typical iPhone main wide camera (~10cm MFD).
    /// Marked uncalibrated in the UI until the user runs the 3-point calibration wizard.
    var isUserCalibrated: Bool {
        samples.count >= 3 && slope < 0
    }

    static let defaultPlaceholder = LensCalibrationCurve(
        samples: [],
        slope: -10.0,
        intercept: 10.0,
        rSquared: 0.0,
        calibratedAt: .distantPast,
        deviceModel: "iPhone"
    )
}

/// Known real-world height presets for stadiametric (bracket) rangefinding.
struct ReferenceObjectPreset: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var heightMeters: Double
    var systemImage: String

    static let presets: [ReferenceObjectPreset] = [
        ReferenceObjectPreset(id: "head", name: "人頭（頭頂至下巴）", heightMeters: 0.24, systemImage: "person.crop.circle"),
        ReferenceObjectPreset(id: "torso", name: "半身（頭頂至腰）", heightMeters: 0.72, systemImage: "person.bust"),
        ReferenceObjectPreset(id: "adult", name: "成人全身", heightMeters: 1.70, systemImage: "figure.stand"),
        ReferenceObjectPreset(id: "door", name: "標準門框高度", heightMeters: 2.05, systemImage: "door.left.hand.closed"),
        ReferenceObjectPreset(id: "car", name: "轎車車高", heightMeters: 1.48, systemImage: "car.side"),
        ReferenceObjectPreset(id: "a4", name: "A4 紙長邊", heightMeters: 0.297, systemImage: "doc")
    ]
}

struct DepthOfFieldResult: Equatable {
    var subjectDistanceMeters: Double
    var hyperfocalMeters: Double
    var nearLimitMeters: Double
    var farLimitMeters: Double // `.infinity` when beyond hyperfocal

    var totalDepthMeters: Double {
        farLimitMeters.isInfinite ? .infinity : max(0, farLimitMeters - nearLimitMeters)
    }

    var isCriticalShallow: Bool {
        !farLimitMeters.isInfinite && totalDepthMeters < 0.35
    }
}
