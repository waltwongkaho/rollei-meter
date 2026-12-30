import Foundation

enum MeteringMode: String, CaseIterable, Codable, Identifiable {
    case spot = "spot"
    case centerWeighted = "center"
    case matrix = "matrix"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .spot: return "點測光"
        case .centerWeighted: return "中央重點"
        case .matrix: return "平均測光"
        }
    }

    var shortLabel: String {
        switch self {
        case .spot: return "點測"
        case .centerWeighted: return "中央"
        case .matrix: return "平均"
        }
    }

    var systemImage: String {
        switch self {
        case .spot: return "smallcircle.filled.circle"
        case .centerWeighted: return "circle.dashed.inset.filled"
        case .matrix: return "square.grid.3x3"
        }
    }
}

enum ExposurePriority: String, CaseIterable, Codable, Identifiable {
    case aperturePriority = "A"
    case shutterPriority = "S"
    case manual = "M"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .aperturePriority: return "光圈先決"
        case .shutterPriority: return "快門先決"
        case .manual: return "全手動"
        }
    }
}

struct FilmStockISO {
    static let standardValues: [Double] = [
        25, 50, 64, 100, 125, 160, 200, 250, 400, 800, 1600, 3200
    ]
}

struct ExposureReading: Equatable {
    /// Measured scene brightness at ISO 100 (`EV100`).
    var ev100: Double
    /// Camera hardware snapshot used for debugging & calibration.
    var rawShutterSeconds: Double
    var rawISO: Double
    var rawAperture: Double
    /// Relative luminance adjustment applied by spot/center-weighted sampling (in stops).
    var meteringDeltaEV: Double
    var timestamp: Date

    /// Exposure Value adjusted for the film ISO loaded in the Rollei 35.
    func targetEV(forFilmISO iso: Double, compensationEV: Double = 0) -> Double {
        ev100 + log2(max(iso, 1.0) / 100.0) + compensationEV
    }

    /// Approximate illuminance in lux (`lux ≈ 2.5 * 2^EV100`).
    var estimatedLux: Double {
        2.5 * pow(2.0, ev100)
    }

    static let placeholder = ExposureReading(
        ev100: 11.0,
        rawShutterSeconds: 1.0 / 250.0,
        rawISO: 100,
        rawAperture: 1.6,
        meteringDeltaEV: 0,
        timestamp: Date()
    )
}

enum ExposureFormatting {
    static func formatAperture(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.05 {
            return String(format: "f/%.0f", value)
        }
        return String(format: "f/%.1f", value)
    }

    static func formatShutter(_ seconds: Double) -> String {
        if seconds <= 0 { return "—" }
        if seconds >= 0.75 {
            if abs(seconds.rounded() - seconds) < 0.05 {
                return String(format: "%.0f\"", seconds)
            }
            return String(format: "%.1f\"", seconds)
        }
        let denom = Int((1.0 / seconds).rounded())
        return "1/\(max(1, denom))"
    }

    static func formatEV(_ ev: Double) -> String {
        String(format: "%.1f", ev)
    }

    static func formatDelta(_ delta: Double) -> String {
        if abs(delta) < 0.05 { return "±0.0" }
        return String(format: "%+.1f", delta)
    }
}
