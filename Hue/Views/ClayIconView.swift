import SwiftUI

struct ClayIconView: View {
    var icon: ClayIcon
    var size: CGFloat = 34

    var body: some View {
        iconBody
            .frame(width: size, height: size)
            .shadow(color: Color(hex: 0xC9A48C).opacity(0.28), radius: 2, y: 2)
    }

    @ViewBuilder
    private var iconBody: some View {
        switch icon {
        case .lamp:
            LampIcon()
        case .sofa:
            SofaIcon()
        case .moon:
            MoonIcon()
        case .house:
            HouseIcon()
        case .cloud:
            CloudIcon()
        case .sun:
            SunIcon()
        case .popcorn:
            PopcornIcon()
        case .headset:
            HeadsetIcon()
        case .balloons:
            BalloonIcon()
        }
    }
}

private struct LampIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xF0C2AA), Color(hex: 0xD9A184)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.46, height: h * 0.12)
                    .position(x: w * 0.5, y: h * 0.86)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: 0xE2B196))
                    .frame(width: w * 0.07, height: h * 0.28)
                    .position(x: w * 0.5, y: h * 0.66)
                Trapezoid(topInset: 0.22)
                    .fill(LinearGradient(colors: [Color(hex: 0xF8D7C6), Color(hex: 0xE7A88C)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.72, height: h * 0.38)
                    .position(x: w * 0.5, y: h * 0.34)
            }
        }
    }
}

private struct SofaIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cushion = Color(hex: 0xF3B7AE)
            let body = Color(hex: 0xE8928A)
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.14, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xF6C4BC), body], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.94, height: h * 0.5)
                    .position(x: w * 0.5, y: h * 0.62)
                RoundedRectangle(cornerRadius: w * 0.12, style: .continuous)
                    .fill(Color(hex: 0xF3B0A6))
                    .frame(width: w * 0.2, height: h * 0.42)
                    .position(x: w * 0.16, y: h * 0.58)
                RoundedRectangle(cornerRadius: w * 0.12, style: .continuous)
                    .fill(Color(hex: 0xF3B0A6))
                    .frame(width: w * 0.2, height: h * 0.42)
                    .position(x: w * 0.84, y: h * 0.58)
                HStack(spacing: w * 0.03) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(cushion)
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color(hex: 0xF8D2CC))
                }
                .frame(width: w * 0.5, height: h * 0.26)
                .position(x: w * 0.5, y: h * 0.58)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(hex: 0xF8D0CA))
                    .frame(width: w * 0.46, height: h * 0.12)
                    .position(x: w * 0.5, y: h * 0.36)
            }
        }
    }
}

private struct MoonIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Crescent()
                    .fill(
                        LinearGradient(colors: [Color(hex: 0xDDD0F6), Color(hex: 0xB7A4E6)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: FillStyle(eoFill: true)
                    )
                    .frame(width: w * 0.58, height: w * 0.58)
                    .position(x: w * 0.4, y: h * 0.5)
                Circle()
                    .fill(Color(hex: 0xC7B6F0))
                    .frame(width: w * 0.1, height: w * 0.1)
                    .position(x: w * 0.78, y: h * 0.28)
                Circle()
                    .fill(Color(hex: 0xD9CCF7))
                    .frame(width: w * 0.07, height: w * 0.07)
                    .position(x: w * 0.66, y: h * 0.16)
            }
        }
    }
}

private struct HouseIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xF6C7A4), Color(hex: 0xE7A57A)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.58, height: h * 0.42)
                    .position(x: w * 0.5, y: h * 0.66)
                HouseRoof()
                    .fill(LinearGradient(colors: [Color(hex: 0xF8D3B4), Color(hex: 0xE8A878)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.78, height: h * 0.38)
                    .position(x: w * 0.5, y: h * 0.36)
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Color(hex: 0xF8E6D6))
                    .frame(width: w * 0.16, height: h * 0.18)
                    .position(x: w * 0.5, y: h * 0.74)
            }
        }
    }
}

private struct CloudIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Circle().fill(Color(hex: 0xF7FBFF)).frame(width: w * 0.38).position(x: w * 0.38, y: h * 0.48)
                Circle().fill(Color(hex: 0xE7F1FA)).frame(width: w * 0.42).position(x: w * 0.58, y: h * 0.42)
                Circle().fill(Color(hex: 0xF4F8FC)).frame(width: w * 0.28).position(x: w * 0.68, y: h * 0.56)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xF7FBFF), Color(hex: 0xD5E6F6)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.72, height: h * 0.32)
                    .position(x: w * 0.5, y: h * 0.64)
            }
        }
    }
}

private struct SunIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    Capsule()
                        .fill(Color(hex: 0xF6C453))
                        .frame(width: w * 0.08, height: h * 0.16)
                        .offset(y: -h * 0.34)
                        .rotationEffect(.degrees(Double(index) * 45))
                }
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0xFFE28A), Color(hex: 0xF6C24E)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.46, height: w * 0.46)
            }
            .frame(width: w, height: h)
        }
    }
}

private struct PopcornIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Trapezoid(topInset: -0.12)
                    .fill(LinearGradient(colors: [Color.white, Color(hex: 0xF4E4DA)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.7, height: h * 0.46)
                    .position(x: w * 0.5, y: h * 0.7)
                Trapezoid(topInset: -0.12)
                    .fill(Color(hex: 0xE25B55))
                    .frame(width: w * 0.16, height: h * 0.46)
                    .position(x: w * 0.34, y: h * 0.7)
                Trapezoid(topInset: -0.12)
                    .fill(Color(hex: 0xE25B55))
                    .frame(width: w * 0.16, height: h * 0.46)
                    .position(x: w * 0.66, y: h * 0.7)
                Circle().fill(Color(hex: 0xFFF8F1)).frame(width: w * 0.32).position(x: w * 0.34, y: h * 0.36)
                Circle().fill(Color(hex: 0xFFE3C4)).frame(width: w * 0.36).position(x: w * 0.56, y: h * 0.26)
                Circle().fill(Color(hex: 0xFFF1E0)).frame(width: w * 0.28).position(x: w * 0.7, y: h * 0.38)
            }
        }
    }
}

private struct HeadsetIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Capsule()
                    .stroke(Color(hex: 0xB7A6E8), lineWidth: max(2, w * 0.08))
                    .frame(width: w * 0.72, height: h * 0.46)
                    .position(x: w * 0.5, y: h * 0.4)
                RoundedRectangle(cornerRadius: w * 0.16, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xD7CCF6), Color(hex: 0xA894E2)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.78, height: h * 0.38)
                    .position(x: w * 0.5, y: h * 0.58)
                HStack(spacing: w * 0.08) {
                    Circle().fill(Color(hex: 0xF4EFFF))
                    Circle().fill(Color(hex: 0xF4EFFF))
                }
                .frame(width: w * 0.46, height: h * 0.18)
                .position(x: w * 0.5, y: h * 0.58)
            }
        }
    }
}

private struct BalloonIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xF7C2D4), Color(hex: 0xE989A8)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.28, height: h * 0.4)
                    .position(x: w * 0.34, y: h * 0.36)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xF8D0DC), Color(hex: 0xEFA0B6)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.3, height: h * 0.44)
                    .position(x: w * 0.56, y: h * 0.32)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xF6B7CC), Color(hex: 0xE07A9A)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.24, height: h * 0.36)
                    .position(x: w * 0.72, y: h * 0.4)
                Path { path in
                    path.move(to: CGPoint(x: w * 0.34, y: h * 0.56))
                    path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.86), control: CGPoint(x: w * 0.28, y: h * 0.74))
                    path.move(to: CGPoint(x: w * 0.56, y: h * 0.54))
                    path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.86), control: CGPoint(x: w * 0.62, y: h * 0.72))
                    path.move(to: CGPoint(x: w * 0.72, y: h * 0.58))
                    path.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.86), control: CGPoint(x: w * 0.78, y: h * 0.74))
                }
                .stroke(Color(hex: 0xE7A0B4), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
        }
    }
}

private struct Trapezoid: Shape {
    var topInset: CGFloat

    func path(in rect: CGRect) -> Path {
        let inset = rect.width * topInset
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct Crescent: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addEllipse(in: rect)
        let cut = CGRect(
            x: rect.minX + rect.width * 0.32,
            y: rect.minY - rect.height * 0.06,
            width: rect.width * 0.78,
            height: rect.height * 0.78
        )
        path.addEllipse(in: cut)
        return path
    }

    }

private struct HouseRoof: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
