import SwiftUI

/// Visual replica of the Rollei 35 engraved focus scale & live Depth of Field zone bar.
/// Uses logarithmic mapping from `0.6m` to `15m` (+ `∞`) so the critical wide-open
/// `0.9m – 3.0m` zone gets generous visual resolution.
struct FocusScaleBarView: View {
    let profile: CameraProfile
    let distance: DistanceReading
    let dof: DepthOfFieldResult
    let aperture: Double
    let unit: DistanceUnit
    let suggestedMarkMeters: Double?
    let isToleranceTight: Bool

    private let minLogM = 0.6
    private let maxLogM = 18.0

    private func normalizedX(for meters: Double) -> CGFloat {
        if meters.isInfinite || meters >= maxLogM { return 1.0 }
        let clamped = max(minLogM, min(maxLogM, meters))
        let ratio = (log(clamped) - log(minLogM)) / (log(maxLogM) - log(minLogM))
        return CGFloat(ratio)
    }

    private func formatLimit(_ meters: Double) -> String {
        if meters.isInfinite || meters >= 50 { return "∞" }
        switch unit {
        case .meters, .both:
            return meters < 10 ? String(format: "%.2fm", meters) : String(format: "%.1fm", meters)
        case .feet:
            let ft = meters * 3.2808399
            return ft < 10 ? String(format: "%.1fft", ft) : String(format: "%.0fft", ft)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Summary header line
            HStack(spacing: 8) {
                Label {
                    Text("清晰景深")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(RolleiTheme.muted)
                } icon: {
                    Image(systemName: "scope")
                        .font(.caption2)
                        .foregroundStyle(RolleiTheme.amber)
                }

                Text("\(formatLimit(dof.nearLimitMeters)) – \(formatLimit(dof.farLimitMeters))")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(RolleiTheme.ivory)

                if !dof.totalDepthMeters.isInfinite {
                    let spanCM = dof.totalDepthMeters * 100
                    Text(spanCM < 100 ? String(format: "(%.0fcm)", spanCM) : String(format: "(%.2fm)", dof.totalDepthMeters))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(isToleranceTight ? RolleiTheme.danger : RolleiTheme.amber)
                }

                Spacer()

                if let mark = suggestedMarkMeters {
                    Text(String(format: "鏡筒轉至 %.1fm", mark))
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(RolleiTheme.amber, in: Capsule())
                } else {
                    Text("鏡筒轉至 ∞")
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(RolleiTheme.amber, in: Capsule())
                }
            }

            // Engraved distance scale + live DoF zone highlight
            GeometryReader { geo in
                let w = geo.size.width
                let nearX = normalizedX(for: dof.nearLimitMeters) * w
                let farX = normalizedX(for: dof.farLimitMeters) * w
                let focusX = normalizedX(for: distance.meters) * w
                let mfdX = normalizedX(for: profile.minFocusMeters) * w
                let hyperX = normalizedX(for: dof.hyperfocalMeters) * w

                ZStack(alignment: .leading) {
                    // Track base
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.black.opacity(0.65))
                        .frame(height: 18)

                    // Out-of-range zone (< 0.9m minimum focus distance)
                    Rectangle()
                        .fill(RolleiTheme.danger.opacity(0.28))
                        .frame(width: max(0, mfdX), height: 18)
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    // Live sharp DoF band
                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            (isToleranceTight ? RolleiTheme.danger : RolleiTheme.amber)
                                .opacity(0.45)
                        )
                        .frame(width: max(3, farX - nearX), height: 14)
                        .offset(x: nearX)

                    // Hyperfocal marker tick
                    Rectangle()
                        .fill(RolleiTheme.good.opacity(0.85))
                        .frame(width: 2, height: 22)
                        .offset(x: min(w - 2, max(0, hyperX)))

                    // Rollei barrel engraved ticks
                    ForEach(profile.focusMarksMeters, id: \.self) { mark in
                        let tx = normalizedX(for: mark) * w
                        VStack(spacing: 1) {
                            Rectangle()
                                .fill(RolleiTheme.ivory.opacity(0.75))
                                .frame(width: 1, height: 7)
                            Text(mark == floor(mark) ? String(format: "%.0f", mark) : String(format: "%.1f", mark))
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(RolleiTheme.ivory.opacity(0.8))
                        }
                        .position(x: tx, y: 26)
                    }

                    // Infinity mark
                    VStack(spacing: 1) {
                        Rectangle()
                            .fill(RolleiTheme.ivory.opacity(0.75))
                            .frame(width: 1, height: 7)
                        Text("∞")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(RolleiTheme.ivory.opacity(0.85))
                    }
                    .position(x: w - 6, y: 26)

                    // Live measured subject needle
                    VStack(spacing: 0) {
                        Circle()
                            .fill(distance.isWithinRolleiCloseLimit ? RolleiTheme.danger : RolleiTheme.ivory)
                            .frame(width: 7, height: 7)
                        Rectangle()
                            .fill(distance.isWithinRolleiCloseLimit ? RolleiTheme.danger : RolleiTheme.ivory)
                            .frame(width: 2.5, height: 16)
                    }
                    .position(x: min(w - 2, max(2, focusX)), y: 9)
                }
            }
            .frame(height: 36)

            // Hyperfocal & wide-open alert footer
            HStack {
                Text(String(format: "超焦距 H = %.1fm (%@)", dof.hyperfocalMeters, ExposureFormatting.formatAperture(aperture)))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(RolleiTheme.good.opacity(0.9))

                Spacer()

                if distance.isWithinRolleiCloseLimit {
                    Label("小於 Rollei 最近對焦 0.9m", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(RolleiTheme.danger)
                } else if isToleranceTight {
                    Label("大光圈景深極淺，建議鎖定雙次確認", systemImage: "exclamationmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(RolleiTheme.caution)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(RolleiTheme.hairline, lineWidth: 1)
        )
    }
}
