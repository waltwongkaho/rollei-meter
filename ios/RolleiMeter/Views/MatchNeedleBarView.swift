import SwiftUI

/// Classic Rollei 35 match-needle indicator showing stops over/under target film exposure.
struct MatchNeedleBarView: View {
    let deltaStops: Double
    let isHandshakeWarning: Bool
    let targetEV: Double

    private var clampedDelta: Double {
        max(-3.0, min(3.0, deltaStops))
    }

    private var needleColor: Color {
        if abs(deltaStops) <= 0.35 { return RolleiTheme.good }
        if abs(deltaStops) <= 1.0 { return RolleiTheme.amber }
        return RolleiTheme.danger
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("測光指針")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(RolleiTheme.muted)

                Text(ExposureFormatting.formatDelta(deltaStops) + " EV")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(needleColor)

                Spacer()

                if isHandshakeWarning {
                    Label("慢快門留意手震", systemImage: "hand.raised.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(RolleiTheme.caution)
                } else {
                    Text(String(format: "目標 EV %.1f", targetEV))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(RolleiTheme.muted)
                }
            }

            GeometryReader { geo in
                let w = geo.size.width
                let center = w / 2
                let needleX = center + CGFloat(clampedDelta / 3.0) * (w / 2 - 8)

                ZStack {
                    // Scale ticks (-3 to +3)
                    HStack(spacing: 0) {
                        ForEach(-6...6, id: \.self) { half in
                            Spacer(minLength: 0)
                            Rectangle()
                                .fill(half == 0 ? RolleiTheme.amber : RolleiTheme.ivory.opacity(half % 2 == 0 ? 0.65 : 0.28))
                                .frame(width: half == 0 ? 2 : 1, height: half == 0 ? 14 : (half % 2 == 0 ? 10 : 6))
                            Spacer(minLength: 0)
                        }
                    }

                    // Center match-circle (Rollei 35 signature lollipop ring!)
                    Circle()
                        .stroke(RolleiTheme.amber, lineWidth: 2)
                        .frame(width: 14, height: 14)
                        .position(x: center, y: geo.size.height / 2)

                    // Moving exposure needle
                    RoundedRectangle(cornerRadius: 2)
                        .fill(needleColor)
                        .frame(width: 4, height: 18)
                        .shadow(color: needleColor.opacity(0.6), radius: 3)
                        .position(x: needleX, y: geo.size.height / 2)
                }
            }
            .frame(height: 20)

            HStack {
                Text("-3")
                Spacer()
                Text("-1")
                Spacer()
                Text("0")
                    .foregroundStyle(RolleiTheme.amber)
                Spacer()
                Text("+1")
                Spacer()
                Text("+3")
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(RolleiTheme.muted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RolleiTheme.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(RolleiTheme.hairline, lineWidth: 1)
        )
    }
}
