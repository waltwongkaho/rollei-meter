import SwiftUI

struct ShotLogView: View {
    @ObservedObject var store: ShotLogStore
    let unit: DistanceUnit
    @Environment(\.dismiss) private var dismiss

    @State private var showNewRollAlert = false
    @State private var newRollName = ""
    @State private var newFilmStock = "Kodak Gold 200"
    @State private var newISO = 200.0
    @State private var exportedCSV = ""
    @State private var showCSVSheet = false

    var body: some View {
        NavigationStack {
            List {
                if let roll = store.activeRoll {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(roll.name)
                                    .font(.headline)
                                    .foregroundStyle(RolleiTheme.ivory)
                                Text("\(roll.filmStock) · ISO \(Int(roll.iso)) · \(roll.entries.count)/\(roll.totalFrames) 張")
                                    .font(.caption)
                                    .foregroundStyle(RolleiTheme.muted)
                            }
                            Spacer()
                            Button {
                                exportedCSV = store.exportCSV(for: roll)
                                showCSVSheet = true
                            } label: {
                                Label("匯出 CSV", systemImage: "square.and.arrow.up")
                                    .font(.caption.weight(.semibold))
                            }
                            .tint(RolleiTheme.amber)
                        }
                    }

                    Section("已記錄格數") {
                        if roll.entries.isEmpty {
                            Text("在主畫面點擊右下角底片圖示即可記錄當前測光與焦距。長按可開啟此紀錄簿。")
                                .font(.caption)
                                .foregroundStyle(RolleiTheme.muted)
                        } else {
                            ForEach(roll.entries) { entry in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("#\(entry.frameNumber)")
                                            .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                            .foregroundStyle(RolleiTheme.amber)
                                        Text("\(ExposureFormatting.formatAperture(entry.aperture))  \(ExposureFormatting.formatShutter(entry.shutterSeconds))")
                                            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                            .foregroundStyle(RolleiTheme.ivory)
                                        Spacer()
                                        Text(String(format: "%.2fm", entry.distanceMeters))
                                            .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                            .foregroundStyle(RolleiTheme.good)
                                    }
                                    HStack(spacing: 8) {
                                        let farStr = entry.dofFarMeters.isInfinite ? "∞" : String(format: "%.2fm", entry.dofFarMeters)
                                        Text(String(format: "景深 %.2fm–%@", entry.dofNearMeters, farStr))
                                        Text("·")
                                        Text("EV \(ExposureFormatting.formatEV(entry.ev100))")
                                        Text("·")
                                        Text(entry.rangefinderSource.shortLabel)
                                    }
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(RolleiTheme.muted)
                                }
                                .padding(.vertical, 2)
                            }
                            .onDelete { indexSet in
                                for idx in indexSet {
                                    store.deleteEntry(id: roll.entries[idx].id, from: roll.id)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("底片紀錄簿")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("新增底片") { showNewRollAlert = true }
                        .foregroundStyle(RolleiTheme.amber)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(RolleiTheme.amber)
                }
            }
            .alert("建立新底片捲", isPresented: $showNewRollAlert) {
                TextField("名稱（如 Roll #02 · 中環）", text: $newRollName)
                TextField("底片型號", text: $newFilmStock)
                Button("建立") {
                    store.createRoll(
                        name: newRollName,
                        filmStock: newFilmStock,
                        iso: newISO,
                        totalFrames: 36,
                        cameraName: CameraProfile.rollei35S.name
                    )
                    newRollName = ""
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $showCSVSheet) {
                NavigationStack {
                    ScrollView {
                        Text(exportedCSV)
                            .font(.system(.caption2, design: .monospaced))
                            .padding()
                            .textSelection(.enabled)
                    }
                    .navigationTitle("CSV 內容")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            ShareLink(item: exportedCSV)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
