import Foundation
import Combine

/// Local JSON persistence for film rolls and shot metadata.
final class ShotLogStore: ObservableObject {
    @Published var rolls: [FilmRoll] = []
    @Published var activeRollID: UUID?

    private let fileURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = docs.appendingPathComponent("rollei_meter_rolls.json")
        load()
        if rolls.isEmpty {
            let defaultRoll = FilmRoll(
                name: "Roll #01 · Street",
                filmStock: "Kodak Portra 400",
                iso: 400,
                totalFrames: 36,
                cameraName: CameraProfile.rollei35S.name
            )
            rolls = [defaultRoll]
            activeRollID = defaultRoll.id
            save()
        } else if activeRollID == nil {
            activeRollID = rolls.first?.id
        }
    }

    var activeRoll: FilmRoll? {
        guard let id = activeRollID else { return rolls.first }
        return rolls.first(where: { $0.id == id }) ?? rolls.first
    }

    func addEntry(_ entry: ShotLogEntry) {
        guard let targetID = activeRoll?.id,
              let idx = rolls.firstIndex(where: { $0.id == targetID }) else { return }
        var newEntry = entry
        newEntry.frameNumber = rolls[idx].nextFrameNumber
        rolls[idx].entries.insert(newEntry, at: 0)
        save()
    }

    func deleteEntry(id: UUID, from rollID: UUID) {
        guard let idx = rolls.firstIndex(where: { $0.id == rollID }) else { return }
        rolls[idx].entries.removeAll(where: { $0.id == id })
        save()
    }

    func createRoll(name: String, filmStock: String, iso: Double, totalFrames: Int, cameraName: String) {
        let roll = FilmRoll(
            name: name.isEmpty ? "Roll #\(rolls.count + 1)" : name,
            filmStock: filmStock.isEmpty ? "ISO \(Int(iso))" : filmStock,
            iso: iso,
            totalFrames: totalFrames,
            cameraName: cameraName
        )
        rolls.insert(roll, at: 0)
        activeRollID = roll.id
        save()
    }

    func exportCSV(for roll: FilmRoll) -> String {
        var lines = ["Frame,Time,Aperture,Shutter,EV100,Distance(m),DoF_Near(m),DoF_Far(m),RangeSource,Metering,CompEV,Note"]
        let fmt = ISO8601DateFormatter()
        for entry in roll.entries.sorted(by: { $0.frameNumber < $1.frameNumber }) {
            let far = entry.dofFarMeters.isInfinite ? "INF" : String(format: "%.2f", entry.dofFarMeters)
            let escapedNote = entry.note.replacingOccurrences(of: "\"", with: "\"\"")
            lines.append([
                "\(entry.frameNumber)",
                fmt.string(from: entry.timestamp),
                ExposureFormatting.formatAperture(entry.aperture),
                ExposureFormatting.formatShutter(entry.shutterSeconds),
                String(format: "%.1f", entry.ev100),
                String(format: "%.2f", entry.distanceMeters),
                String(format: "%.2f", entry.dofNearMeters),
                far,
                entry.rangefinderSource.shortLabel,
                entry.meteringMode.shortLabel,
                String(format: "%+.1f", entry.compensationEV),
                "\"\(escapedNote)\""
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([FilmRoll].self, from: data) else {
            return
        }
        rolls = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(rolls) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
