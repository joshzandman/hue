import SwiftUI

enum ClayIcon: String, Equatable {
    case lamp
    case sofa
    case moon
    case house
    case cloud
    case sun
    case popcorn
    case headset
    case balloons
}

struct XYColor: Equatable, Hashable {
    var x: Double
    var y: Double
}

struct Swatch: Equatable {
    var xy: XYColor?
    var mirek: Int?

    var color: Color {
        if let xy {
            return HueColorMath.color(xy: xy, brightness: 1)
        }
        if let mirek {
            return HueColorMath.color(mirek: mirek)
        }
        return HueTheme.peach
    }

    static func xy(_ x: Double, _ y: Double) -> Swatch {
        Swatch(xy: XYColor(x: x, y: y), mirek: nil)
    }

    static func temperature(_ mirek: Int) -> Swatch {
        Swatch(xy: nil, mirek: mirek)
    }
}

struct HueGroup: Identifiable, Equatable {
    var id: String
    var name: String
    var kind: String
    var archetype: String
    var groupedLightID: String
    var lightIDs: [String]
    var isOn: Bool
    var brightness: Double
    var swatch: Swatch
    var supportsColor: Bool
    var supportsTemperature: Bool
    var mirekMin: Int
    var mirekMax: Int
    var icon: ClayIcon

    var percentText: String {
        "\(Int(brightness.rounded()))%"
    }
}

struct HueScene: Identifiable, Equatable {
    var id: String
    var name: String
    var groupID: String
    var icon: ClayIcon
    var swatch: Swatch
}

enum ClayIconMap {
    static func roomIcon(archetype: String, name: String) -> ClayIcon {
        let kind = archetype.lowercased()
        switch kind {
        case "bedroom", "kids_bedroom", "guest_room", "nightlight":
            return .moon
        case "living_room", "lounge", "reading", "tv", "recreation":
            return .sofa
        case "office", "computer", "studio":
            return .lamp
        case "home", "hallway", "staircase", "garage", "terrace", "garden", "driveway":
            return .house
        default:
            break
        }
        let lowered = name.lowercased()
        if lowered.contains("bed") || lowered.contains("sleep") { return .moon }
        if lowered.contains("studio") || lowered.contains("office") || lowered.contains("desk") { return .lamp }
        if lowered.contains("down") || lowered.contains("upstairs") || lowered.contains("hall") || lowered.contains("floor") {
            return .house
        }
        if lowered.contains("family") || lowered.contains("living") || lowered.contains("lounge") { return .sofa }
        return .lamp
    }

    static func sceneIcon(name: String) -> ClayIcon {
        let lowered = name.lowercased()
        if lowered.contains("relax") || lowered.contains("rest") || lowered.contains("chill") || lowered.contains("soho") {
            return .cloud
        }
        if lowered.contains("night") || lowered.contains("sleep") || lowered.contains("dim") { return .moon }
        if lowered.contains("movie") || lowered.contains("cinema") || lowered.contains("tv") { return .popcorn }
        if lowered.contains("vr") || lowered.contains("game") { return .headset }
        if lowered.contains("party") || lowered.contains("fest") || lowered.contains("celebrate") { return .balloons }
        if lowered.contains("focus") || lowered.contains("read") || lowered.contains("concentrate")
            || lowered.contains("bright") || lowered.contains("energ") || lowered.contains("sun") {
            return .sun
        }
        return .sun
    }
}

enum ConnectionState: Equatable {
    case searching
    case pairing
    case connecting
    case online
    case offline(String)

    var statusText: String {
        switch self {
        case .searching:
            return "Looking for your Hue Bridge…"
        case .pairing:
            return "Press the button on your Hue Bridge."
        case .connecting:
            return "Connecting to your Hue Bridge…"
        case .online:
            return ""
        case .offline(let message):
            return message
        }
    }

    var showsSpinner: Bool {
        switch self {
        case .searching, .connecting, .pairing:
            return true
        case .online, .offline:
            return false
        }
    }
}

enum AppPrompt: Identifiable, Equatable {
    case deleteScene(HueScene)
    case forgetBridge

    var id: String {
        switch self {
        case .deleteScene(let scene):
            return "delete-\(scene.id)"
        case .forgetBridge:
            return "forget"
        }
    }

    var title: String {
        switch self {
        case .deleteScene(let scene):
            return "Delete \(scene.name)?"
        case .forgetBridge:
            return "Forget this Hue Bridge?"
        }
    }

    var message: String {
        switch self {
        case .deleteScene:
            return "This removes the scene from your Hue Bridge."
        case .forgetBridge:
            return "You will need to press the button on the bridge to connect again."
        }
    }
}
