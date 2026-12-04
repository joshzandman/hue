import SwiftUI

enum HueTheme {
    static let ink = Color(hex: 0x7A4A32)
    static let inkSoft = Color(hex: 0x8C624C)
    static let card = Color(hex: 0xFFF8F2)
    static let canvasTop = Color(hex: 0xFBF3EA)
    static let canvasBottom = Color(hex: 0xF4E0D0)
    static let peach = Color(hex: 0xF0B59A)
    static let coral = Color(hex: 0xE36B5C)
    static let trackOff = Color(hex: 0xE8D5C6)
    static let line = Color(hex: 0xE4CBB8)

    static var canvas: some View {
        LinearGradient(colors: [canvasTop, canvasBottom], startPoint: .top, endPoint: .bottom)
    }

    static func cardShadow(selected: Bool) -> Color {
        Color(hex: 0xC4A088).opacity(selected ? 0.38 : 0.22)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

enum HueColorMath {
    static func color(xy: XYColor, brightness: Double) -> Color {
        let rgb = rgb(xy: xy, brightness: brightness)
        return Color(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2, opacity: 1)
    }

    static func color(mirek: Int) -> Color {
        let rgb = rgb(mirek: mirek)
        return Color(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2, opacity: 1)
    }

    static func rgb(xy: XYColor, brightness: Double) -> (Double, Double, Double) {
        let x = xy.x
        let y = max(xy.y, 0.0001)
        let z = 1 - x - y
        let bigY = max(brightness, 0.15)
        let bigX = (bigY / y) * x
        let bigZ = (bigY / y) * z
        var red = 1.656492 * bigX - 0.354851 * bigY - 0.255038 * bigZ
        var green = -0.707196 * bigX + 1.655397 * bigY + 0.036152 * bigZ
        var blue = 0.051713 * bigX - 0.121364 * bigY + 1.011530 * bigZ
        let peak = max(red, green, blue, 0.0001)
        if peak > 1 {
            red /= peak
            green /= peak
            blue /= peak
        }
        red = gamma(max(0, red))
        green = gamma(max(0, green))
        blue = gamma(max(0, blue))
        return (min(red, 1), min(green, 1), min(blue, 1))
    }

    static func rgb(mirek: Int) -> (Double, Double, Double) {
        let kelvin = max(1000, min(40_000, 1_000_000 / Double(max(mirek, 1))))
        let temp = kelvin / 100
        let red: Double
        let green: Double
        let blue: Double
        if temp <= 66 {
            red = 255
            green = 99.4708025861 * log(temp) - 161.1195681661
            blue = temp <= 19 ? 0 : 138.5177312231 * log(temp - 10) - 305.0447927307
        } else {
            red = 329.698727446 * pow(temp - 60, -0.1332047592)
            green = 288.1221695283 * pow(temp - 60, -0.0755148492)
            blue = 255
        }
        return (clampByte(red), clampByte(green), clampByte(blue))
    }

    static func xy(hue: Double, saturation: Double, value: Double = 1) -> XYColor {
        let rgb = rgb(hue: hue, saturation: saturation, value: value)
        return xy(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    static func xy(red: Double, green: Double, blue: Double) -> XYColor {
        let r = linear(red)
        let g = linear(green)
        let b = linear(blue)
        let bigX = r * 0.4124564 + g * 0.3575761 + b * 0.1804375
        let bigY = r * 0.2126729 + g * 0.7151522 + b * 0.0721750
        let bigZ = r * 0.0193339 + g * 0.1191920 + b * 0.9503041
        let sum = bigX + bigY + bigZ
        guard sum > 0 else { return XYColor(x: 0.32, y: 0.33) }
        return XYColor(x: bigX / sum, y: bigY / sum)
    }

    static func hsv(xy: XYColor) -> (hue: Double, saturation: Double, value: Double) {
        let rgb = rgb(xy: xy, brightness: 1)
        return hsv(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    static func rgb(hue: Double, saturation: Double, value: Double) -> (Double, Double, Double) {
        let h = (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
        let i = Int(h * 6)
        let f = h * 6 - Double(i)
        let p = value * (1 - saturation)
        let q = value * (1 - f * saturation)
        let t = value * (1 - (1 - f) * saturation)
        switch i % 6 {
        case 0: return (value, t, p)
        case 1: return (q, value, p)
        case 2: return (p, value, t)
        case 3: return (p, q, value)
        case 4: return (t, p, value)
        default: return (value, p, q)
        }
    }

    private static func hsv(red: Double, green: Double, blue: Double) -> (hue: Double, saturation: Double, value: Double) {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let delta = maxC - minC
        var hue = 0.0
        if delta > 0.0001 {
            if maxC == red {
                hue = (green - blue) / delta
                if hue < 0 { hue += 6 }
            } else if maxC == green {
                hue = (blue - red) / delta + 2
            } else {
                hue = (red - green) / delta + 4
            }
            hue /= 6
        }
        let saturation = maxC == 0 ? 0 : delta / maxC
        return (hue, saturation, maxC)
    }

    private static func gamma(_ channel: Double) -> Double {
        channel <= 0.0031308 ? 12.92 * channel : 1.055 * pow(channel, 1 / 2.4) - 0.055
    }

    private static func linear(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    private static func clampByte(_ value: Double) -> Double {
        min(max(value, 0), 255) / 255
    }
}
