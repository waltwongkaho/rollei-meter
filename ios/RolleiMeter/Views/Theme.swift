import SwiftUI

enum RolleiTheme {
    static let background = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let surface = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let surfaceElevated = Color(red: 0.16, green: 0.16, blue: 0.19)
    static let hairline = Color.white.opacity(0.12)

    /// Classic Rollei 35 amber / match-needle orange accent.
    static let amber = Color(red: 0.96, green: 0.68, blue: 0.20)
    /// Crisp engraved ivory scale text.
    static let ivory = Color(red: 0.95, green: 0.94, blue: 0.90)
    static let muted = Color.white.opacity(0.55)
    static let good = Color(red: 0.30, green: 0.84, blue: 0.52)
    static let caution = Color(red: 0.98, green: 0.72, blue: 0.18)
    static let danger = Color(red: 0.96, green: 0.32, blue: 0.30)

    static func confidenceColor(_ confidence: DistanceConfidence) -> Color {
        switch confidence {
        case .high: return good
        case .medium: return amber
        case .low: return caution
        case .uncalibrated: return danger
        }
    }
}
