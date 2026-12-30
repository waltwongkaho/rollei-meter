import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var vm: MeterViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("相機與鏡頭預設") {
                    ForEach(CameraProfile.presets) { profile in
                        Button {
                            vm.selectedProfile = profile
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(RolleiTheme.ivory)
                                    Text("\(profile.lensName) · 最近對焦 \(String(format: "%.1fm", profile.minFocusMeters))")
                                        .font(.caption2)
                                        .foregroundStyle(RolleiTheme.muted)
                                }
                                Spacer()
                                if vm.selectedProfile.id == profile.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(RolleiTheme.amber)
                                }
                            }
                        }
                    }
                }

                Section("測光與底片設定") {
                    Stepper(value: $vm.compensationEV, in: -3.0...3.0, step: 0.5) {
                        HStack {
                            Text("曝光補償")
                            Spacer()
                            Text(ExposureFormatting.formatDelta(vm.compensationEV) + " EV")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(RolleiTheme.amber)
                        }
                    }

                    Stepper(value: $vm.calibrationOffsetEV, in: -2.0...2.0, step: 0.1) {
                        HStack {
                            Text("測光表硬體校準偏移")
                            Spacer()
                            Text(String(format: "%+.1f EV", vm.calibrationOffsetEV))
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(RolleiTheme.amber)
                        }
                    }

                    Picker("曝光優先模式", selection: $vm.exposurePriority) {
                        ForEach(ExposurePriority.allCases) { p in
                            Text(p.label).tag(p)
                        }
                    }
                }

                Section("估焦與景深計算") {
                    Picker("距離單位", selection: $vm.distanceUnit) {
                        ForEach(DistanceUnit.allCases) { u in
                            Text(u.displayName).tag(u)
                        }
                    }

                    Toggle("嚴格彌散圓 (0.025mm，大光圈更保守)", isOn: $vm.strictCoC)
                    Toggle("顯示 40mm 取景參考框線", isOn: $vm.showBrightlineFrame)
                    Toggle("觸覺震動回饋", isOn: $vm.enableHaptics)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("傾角測距持機高度")
                            Spacer()
                            Text(String(format: "%.2f m", vm.cameraHeightMeters))
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(RolleiTheme.amber)
                        }
                        Slider(value: $vm.cameraHeightMeters, in: 0.60...2.00, step: 0.05)
                            .tint(RolleiTheme.amber)
                        Text("眼平取景約 1.50–1.65m；腰平取景約 0.95–1.10m。")
                            .font(.caption2)
                            .foregroundStyle(RolleiTheme.muted)
                    }
                }

                Section("非 LiDAR 測距說明（基本版 iPhone）") {
                    Text(vm.hasLiDAR ? "偵測到此機型具備 LiDAR 掃描儀，已自動啟用 LiDAR 模式。" : "偵測到此機型無 LiDAR 掃描儀（基本版 iPhone 18 適用）。App 已內建 4 種免 LiDAR 測距引擎：AF 鏡片位置（需 3 點校準）、ARKit 平面追蹤、雙點視差三角測距、傾角地面與比例尺測距。")
                        .font(.caption)
                        .foregroundStyle(RolleiTheme.muted)

                    Button("開啟 AF 鏡片校準精靈") {
                        dismiss()
                        vm.showCalibrationSheet = true
                    }
                    .foregroundStyle(RolleiTheme.amber)
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(RolleiTheme.amber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
