import Foundation

struct FilmRoll: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var filmStock: String
    var iso: Double
    var totalFrames: Int = 36
    var cameraName: String
    var createdAt: Date = Date()
    var entries: [ShotLogEntry] = []

    var nextFrameNumber: Int {
        (entries.map(\.frameNumber).max() ?? 0) + 1
    }
}

struct ShotLogEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var frameNumber: Int
    var timestamp: Date = Date()
    var aperture: Double
    var shutterSeconds: Double
    var ev100: Double
    var distanceMeters: Double
    var dofNearMeters: Double
    var dofFarMeters: Double
    var rangefinderSource: RangefinderMode
    var meteringMode: MeteringMode
    var compensationEV: Double
    var note: String = ""
}
