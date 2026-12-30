import SwiftUI
import UIKit

/// Guided 3-to-4 point `AVCaptureDevice.lensPosition` calibration wizard.
/// Because Apple explicitly documents that `lensPosition` varies between individual iPhone units,
/// calibrating against a tape measure once takes ~30 seconds and makes non-LiDAR close-range AF
/// distance estimates accurate enough for Rollei 35 S wide-open f/2.8 shots.
struct RangefinderCalibrationSheet: View {
    @ObservedObject var vm: MeterViewModel
    @Environment(\.dismiss) private var dismiss

    private let targetDistances: [Double] = [0.9, 1.5, 2.5, 4.0]
    @State private var samples: [LensCalibrationSample] = []
    @State private var statusMessage: String = "將相機對準有紋理的目標（如報紙、牆畫或人臉），先讓手機對焦穩定後點擊採樣。"
    @State private var fittedCurve: LensCalibrationCurve?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // Live lens position gauge
                VStack(spacing: 6) {
                    Text("即時鏡頭 AF 位置 (lensPosition)")
                        .font(.caption)
                        .foregroundStyle(RolleiTheme.muted)
                    Text(String(format: "%.3f", vm.cameraService.isUsingSimulatorFallback ? vm.simulatorLensPosition : vm.cameraService.lensPosition))
                        .font(.system(.largeTitle, design: .monospaced).weight(.bold))
                        .foregroundStyle(RolleiTheme.amber)
                    Text(vm.cameraService.isAdjustingFocus ? "正在自動對焦..." : "對焦已穩定，可點擊下方距離採樣")
                        .font(.caption2)
                        .foregroundStyle(vm.cameraService.isAdjustingFocus ? RolleiTheme.caution : RolleiTheme.good)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 14))

                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(RolleiTheme.ivory.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                // Distance sampling buttons
                VStack(spacing: 10) {
                    ForEach(targetDistances, id: \.self) { dist in
                        let captured = samples.first(where: { abs($0.distanceMeters - dist) < 0.05 })
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(format: "%.1f 公尺 (%.1f ft)", dist, dist * 3.28084))
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(RolleiTheme.ivory)
                                if let sample = captured {
                                    Text(String(format: "已記錄 lensPosition = %.3f", sample.lensPosition))
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(RolleiTheme.good)
                                } else {
                                    Text("請用捲尺量出手機到目標的直線距離")
                                        .font(.caption2)
                                        .foregroundStyle(RolleiTheme.muted)
                                }
                            }
                            Spacer()
                            Button(captured == nil ? "採樣" : "重採") {
                                recordSample(distanceMeters: dist)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(captured == nil ? RolleiTheme.amber : RolleiTheme.surfaceElevated)
                            .foregroundStyle(captured == nil ? .black : RolleiTheme.ivory)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                if let curve = fittedCurve {
                    HStack {
                        Image(systemName: curve.rSquared >= 0.96 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(curve.rSquared >= 0.96 ? RolleiTheme.good : RolleiTheme.caution)
                        Text(String(format: "線性擬合完成 · R² = %.3f (%@)", curve.rSquared, curve.rSquared >= 0.96 ? "極佳" : "建議重採對焦不穩點"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(RolleiTheme.ivory)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(RolleiTheme.surface, in: Capsule())
                }

                Spacer()

                HStack(spacing: 12) {
                    Button("清除重來") {
                        samples.removeAll()
                        fittedCurve = nil
                        statusMessage = "已清除採樣點，請從 0.9m 開始重新採樣。"
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(RolleiTheme.ivory)

                    Button("儲存校準曲線") {
                        if let curve = fittedCurve {
                            vm.applyNewCalibrationCurve(curve)
                            dismiss()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(fittedCurve != nil ? RolleiTheme.amber : RolleiTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(fittedCurve != nil ? .black : RolleiTheme.muted)
                    .disabled(fittedCurve == nil)
                }
            }
            .padding()
            .background(RolleiTheme.background.ignoresSafeArea())
            .navigationTitle("iPhone AF 鏡片校準")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(RolleiTheme.amber)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            samples = vm.lensCalibration.samples
            if samples.count >= 3 {
                fittedCurve = vm.lensCalibration
            }
        }
    }

    private func recordSample(distanceMeters: Double) {
        let pos = vm.cameraService.isUsingSimulatorFallback ? vm.simulatorLensPosition : vm.cameraService.lensPosition
        samples.removeAll(where: { abs($0.distanceMeters - distanceMeters) < 0.05 })
        samples.append(LensCalibrationSample(distanceMeters: distanceMeters, lensPosition: pos))
        samples.sort(by: { $0.distanceMeters < $1.distanceMeters })

        if samples.count >= 3 {
            if let curve = OpticalMath.fitLensCalibrationCurve(samples: samples, deviceModel: UIDevice.current.model) {
                fittedCurve = curve
                statusMessage = "已產生校準曲線，可繼續補滿 4 點或直接儲存。"
            } else {
                fittedCurve = nil
                statusMessage = "異常：較遠距離的 lensPosition 應比近距離大，請確認對焦準星有對準目標後重試。"
            }
        } else {
            statusMessage = "已記錄 \(samples.count)/3 個最低需求採樣點。"
        }
    }
}
