import SwiftUI

struct ColorEditor: View {
    var group: HueGroup
    var onColor: (XYColor, Bool) -> Void
    var onTemperature: (Int, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(group.name)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(HueTheme.ink)
            if group.supportsColor {
                ColorWheel(swatch: group.swatch) { hue, saturation, commit in
                    onColor(HueColorMath.xy(hue: hue, saturation: max(saturation, 0.15)), commit)
                }
            }
            if group.supportsTemperature {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Warmth")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(HueTheme.inkSoft)
                    WarmthSlider(
                        mirek: group.swatch.mirek ?? 320,
                        range: group.mirekMin...group.mirekMax
                    ) { value, commit in
                        onTemperature(value, commit)
                    }
                }
            }
            if !group.supportsColor && !group.supportsTemperature {
                Text("These lights don’t have a color control.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(HueTheme.inkSoft)
            }
        }
        .padding(16)
        .frame(width: 230)
        .background(HueTheme.card)
    }
}

private struct ColorWheel: View {
    var swatch: Swatch
    var onPick: (Double, Double, Bool) -> Void

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .fill(AngularGradient(colors: wheelColors, center: .center))
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white, Color.white.opacity(0.0)],
                            center: .center,
                            startRadius: 0,
                            endRadius: side / 2
                        )
                    )
                Circle()
                    .stroke(Color.white.opacity(0.8), lineWidth: 3)
                indicator(in: side)
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let pick = pick(at: value.location, side: side)
                        onPick(pick.0, pick.1, false)
                    }
                    .onEnded { value in
                        let pick = pick(at: value.location, side: side)
                        onPick(pick.0, pick.1, true)
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Color")
    }

    private var wheelColors: [Color] {
        stride(from: 0.0, through: 1.0, by: 0.1).map { hue in
            Color(hue: hue, saturation: 0.85, brightness: 1)
        }
    }

    private func indicator(in side: CGFloat) -> some View {
        let hsv: (hue: Double, saturation: Double, value: Double)
        if let xy = swatch.xy {
            hsv = HueColorMath.hsv(xy: xy)
        } else {
            hsv = (0, 0, 1)
        }
        let radius = (side / 2 - 10) * min(max(hsv.saturation, 0), 1)
        let angle = hsv.hue * 2 * .pi
        return Circle()
            .fill(Color.white)
            .frame(width: 16, height: 16)
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            .position(
                x: side / 2 + sin(angle) * radius,
                y: side / 2 - cos(angle) * radius
            )
    }

    private func pick(at point: CGPoint, side: CGFloat) -> (Double, Double) {
        let center = side / 2
        let dx = point.x - center
        let dy = point.y - center
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let hue = angle / (2 * .pi)
        let saturation = min(hypot(dx, dy) / max(center - 8, 1), 1)
        return (hue, saturation)
    }
}

private struct WarmthSlider: View {
    var mirek: Int
    var range: ClosedRange<Int>
    var onChange: (Int, Bool) -> Void

    var body: some View {
        Slider(
            value: Binding(
                get: { Double(mirek) },
                set: { onChange(Int($0.rounded()), false) }
            ),
            in: Double(range.lowerBound)...Double(range.upperBound),
            onEditingChanged: { editing in
                if !editing { onChange(mirek, true) }
            }
        )
        .tint(HueColorMath.color(mirek: mirek))
        .accessibilityLabel("Warmth")
    }
}
