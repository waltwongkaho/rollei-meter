import Foundation

/// Represents a scale-focus (zone-focus) camera and lens configuration.
struct CameraProfile: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var lensName: String
    var focalLengthMM: Double
    var maxAperture: Double
    var minAperture: Double
    var minFocusMeters: Double
    /// Standard full-stop apertures supported by the camera's aperture dial.
    var apertures: [Double]
    /// Leaf shutter speeds in seconds (excluding Bulb, which is handled separately).
    var shutterSpeeds: [Double]
    /// Physical distance markings engraved on the lens barrel (meters).
    var focusMarksMeters: [Double]
    /// Classic feet markings engraved on the lens barrel.
    var focusMarksFeet: [Double]

    var supportsBulb: Bool = true

    static let rollei35S = CameraProfile(
        id: "rollei_35_s",
        name: "Rollei 35 S / SE",
        lensName: "Sonnar 40mm f/2.8 HFT",
        focalLengthMM: 40,
        maxAperture: 2.8,
        minAperture: 22,
        minFocusMeters: 0.9,
        apertures: [2.8, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0],
        shutterSpeeds: [1.0/500, 1.0/250, 1.0/125, 1.0/60, 1.0/30, 1.0/15, 1.0/8, 1.0/4, 1.0/2],
        focusMarksMeters: [0.9, 1.0, 1.2, 1.5, 2.0, 3.0, 6.0],
        focusMarksFeet: [3.0, 3.5, 4.0, 5.0, 7.0, 10.0, 20.0]
    )

    static let rollei35T = CameraProfile(
        id: "rollei_35_t",
        name: "Rollei 35 / T / TE",
        lensName: "Tessar 40mm f/3.5",
        focalLengthMM: 40,
        maxAperture: 3.5,
        minAperture: 22,
        minFocusMeters: 0.9,
        apertures: [3.5, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0],
        shutterSpeeds: [1.0/500, 1.0/250, 1.0/125, 1.0/60, 1.0/30, 1.0/15, 1.0/8, 1.0/4, 1.0/2],
        focusMarksMeters: [0.9, 1.0, 1.2, 1.5, 2.0, 3.0, 6.0],
        focusMarksFeet: [3.0, 3.5, 4.0, 5.0, 7.0, 10.0, 20.0]
    )

    static let rollei35B = CameraProfile(
        id: "rollei_35_b",
        name: "Rollei 35 B / LED",
        lensName: "Triotar 40mm f/3.5",
        focalLengthMM: 40,
        maxAperture: 3.5,
        minAperture: 22,
        minFocusMeters: 0.9,
        apertures: [3.5, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0],
        shutterSpeeds: [1.0/500, 1.0/250, 1.0/125, 1.0/60, 1.0/30],
        focusMarksMeters: [0.9, 1.0, 1.2, 1.5, 2.0, 3.0, 6.0],
        focusMarksFeet: [3.0, 3.5, 4.0, 5.0, 7.0, 10.0, 20.0]
    )

    static let minox35GT = CameraProfile(
        id: "minox_35_gt",
        name: "Minox 35 GT / GL",
        lensName: "Color-Minotar 35mm f/2.8",
        focalLengthMM: 35,
        maxAperture: 2.8,
        minAperture: 16,
        minFocusMeters: 0.9,
        apertures: [2.8, 4.0, 5.6, 8.0, 11.0, 16.0],
        shutterSpeeds: [1.0/500, 1.0/250, 1.0/125, 1.0/60, 1.0/30, 1.0/15, 1.0/8, 1.0/4, 1.0/2, 1.0],
        focusMarksMeters: [0.9, 1.2, 1.5, 2.0, 3.0, 5.0, 10.0],
        focusMarksFeet: [3.0, 4.0, 5.0, 7.0, 10.0, 16.0, 30.0]
    )

    static let presets: [CameraProfile] = [rollei35S, rollei35T, rollei35B, minox35GT]

    /// Safe handheld shutter speed heuristic (`~1 / focalLength`, rounded to Rollei dial stops).
    var minHandheldShutterSeconds: Double {
        1.0 / max(30.0, focalLengthMM)
    }

    /// 35mm full-frame horizontal field of view in degrees (sensor 36mm × 24mm).
    var horizontalFOVDegrees: Double {
        2.0 * atan(18.0 / focalLengthMM) * 180.0 / .pi
    }

    /// 35mm full-frame vertical field of view in degrees.
    var verticalFOVDegrees: Double {
        2.0 * atan(12.0 / focalLengthMM) * 180.0 / .pi
    }
}

enum DistanceUnit: String, CaseIterable, Codable, Identifiable {
    case meters = "m"
    case feet = "ft"
    case both = "m+ft"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .meters: return "公尺 (m)"
        case .feet: return "英尺 (ft)"
        case .both: return "雙單位 (m / ft)"
        }
    }
}
