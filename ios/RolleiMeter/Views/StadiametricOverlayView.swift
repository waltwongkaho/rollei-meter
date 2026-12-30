import SwiftUI

/// Draggable vertical reference bracket used in Stadiametric rangefinding mode.
/// Users align the top/bottom bars to a known-height object (head, adult, door frame, etc.).
struct StadiametricOverlayView: View {
    @Binding var heightFraction: Double
    @Binding var selectedPreset: ReferenceObjectPreset

    var body: some View {
        GeometryReader { geo in
            let bracketH = max(36, min(geo.size.height * 0.88, geo.size.height * heightFraction))
            let topY = (geo.size.height - bracketH) / 2
            let botY = topY + bracketH

            ZStack {
                // Top horizontal bracket line
                BracketBar(label: selectedPreset.name)
                    .position(x: geo.size.width / 2, y: topY)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let newHalf = abs(geo.size.height / 2 - value.location.y)
                                let frac = (newHalf * 2.0) / max(1, geo.size.height)
                                heightFraction = min(max(frac, 0.05), 0.90)
                            }
                    )

                // Connecting dashed center vertical axis
                Path { path in
                    path.move(to: CGPoint(x: geo.size.width / 2, y: topY))
                    path.addLine(to: CGPoint(x: geo.size.width / 2, y: botY))
                }
                .stroke(RolleiTheme.amber.opacity(0.65), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                // Bottom horizontal bracket line
                BracketBar(label: String(format: "%.2fm", selectedPreset.heightMeters))
                    .position(x: geo.size.width / 2, y: botY)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let newHalf = abs(value.location.y - geo.size.height / 2)
                                let frac = (newHalf * 2.0) / max(1, geo.size.height)
                                heightFraction = min(max(frac, 0.05), 0.90)
                            }
                    )

                // Preset selector pill strip at bottom of viewfinder
                VStack {
                    Spacer()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ReferenceObjectPreset.presets) { preset in
                                Button {
                                    selectedPreset = preset
                                } label: {
                                    Label(
                                        String(format: "%@ %.2fm", preset.name.components(separatedBy: "（").first ?? preset.name, preset.heightMeters),
                                        systemImage: preset.systemImage
                                    )
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(selectedPreset.id == preset.id ? .black : RolleiTheme.ivory)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(
                                        selectedPreset.id == preset.id ? RolleiTheme.amber : Color.black.opacity(0.68),
                                        in: Capsule()
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .padding(.bottom, 10)
                }
            }
        }
    }

    private struct BracketBar: View {
        let label: String
        var body: some View {
            HStack(spacing: 6) {
                Rectangle()
                    .fill(RolleiTheme.amber)
                    .frame(width: 58, height: 2.5)
                Text(label)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RolleiTheme.amber, in: Capsule())
                Rectangle()
                    .fill(RolleiTheme.amber)
                    .frame(width: 58, height: 2.5)
            }
        }
    }
}
