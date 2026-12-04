import SwiftUI

struct BrightnessDial: View {
    var brightness: Double
    var tint: Color
    var isOn: Bool
    var onChange: (Double, Bool) -> Void

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let shortest = min(size.width, size.height)
            let nub = max(12, shortest * 0.16)
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(hex: 0xF6E7DA)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Color.white.opacity(0.9), radius: 1, x: -1, y: -1)
                    .shadow(color: Color(hex: 0xC9A48C).opacity(0.35), radius: 8, x: 0, y: 6)
                Circle()
                    .stroke(Color.white.opacity(0.7), lineWidth: 2)
                    .padding(1)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [tint.opacity(isOn ? 1 : 0.45), tint.opacity(isOn ? 0.85 : 0.35)],
                            center: .topLeading,
                            startRadius: 0,
                            endRadius: nub
                        )
                    )
                    .frame(width: nub, height: nub)
                    .shadow(color: tint.opacity(0.35), radius: 2, y: 1)
                    .position(nubPosition(in: size, nub: nub))
            }
            .contentShape(Circle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        onChange(Self.brightness(at: value.location, in: size), false)
                    }
                    .onEnded { value in
                        onChange(Self.brightness(at: value.location, in: size), true)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Brightness")
            .accessibilityValue("\(Int(brightness.rounded())) percent")
            .accessibilityAdjustableAction { direction in
                let step: Double = direction == .increment ? 5 : -5
                let next = min(100, max(0, brightness + step))
                onChange(next, true)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func nubPosition(in size: CGSize, nub: CGFloat) -> CGPoint {
        let angle = Self.angle(for: brightness)
        let radius = min(size.width, size.height) / 2 - nub / 2 - 7
        return CGPoint(
            x: size.width / 2 + sin(angle) * radius,
            y: size.height / 2 - cos(angle) * radius
        )
    }

    /// 0% sits at the lower left and 100% at the lower right, moving clockwise over the top.
    static func angle(for brightness: Double) -> Double {
        let start = 225.0 * .pi / 180
        let sweep = 270.0 * .pi / 180
        return start + sweep * (min(max(brightness, 0), 100) / 100)
    }

    static func brightness(at point: CGPoint, in size: CGSize) -> Double {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = point.x - center.x
        let dy = point.y - center.y
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let start = 225.0 * .pi / 180
        let sweep = 270.0 * .pi / 180
        var delta = angle - start
        if delta < 0 { delta += 2 * .pi }
        if delta > sweep {
            let pastEnd = delta - sweep
            let beforeStart = (2 * .pi) - delta
            return pastEnd < beforeStart ? 100 : 0
        }
        return (delta / sweep) * 100
    }
}
