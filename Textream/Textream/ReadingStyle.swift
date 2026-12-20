import AppKit
import SwiftUI

enum Presentation: String, CaseIterable, Codable {
    case external = "External", fullscreen = "Fullscreen", floating = "Floating", pinned = "Notch"

    var defaults: ReadingStyle {
        switch self {
        case .external: return .elgato
        case .fullscreen: return ReadingStyle(size: 64, horizontal: 8, vertical: 10)
        case .floating, .pinned: return ReadingStyle()
        }
    }
}

struct Ink: Codable, Equatable {
    var red, green, blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(_ color: Color) {
        let rgb = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }
}

enum ScriptWeight: String, CaseIterable, Codable {
    case light, regular, medium, semibold, bold, heavy

    var native: NSFont.Weight {
        switch self {
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        }
    }
}

struct ReadingStyle: Codable, Equatable {
    enum Alignment: String, Codable, CaseIterable { case left, center, right }
    var family = ""
    var weight = ScriptWeight.semibold
    var size = 20.0
    var letters = 0.0
    var words = 0.0
    var line = 1.2
    var paragraph = 0.0
    var horizontal = 4.0
    var vertical = 0.0
    var independent = false
    var left = 4.0, right = 4.0, top = 0.0, bottom = 0.0
    var position = 50.0
    var maxWidth = 0.0
    var alignment = Alignment.left
    var unread = Ink(1, 1, 1)
    var spoken = Ink(1, 1, 1)
    var active = Ink(1, 1, 1)
    var background = Ink(0, 0, 0)
    var opacity = 30.0

    static let elgato = ReadingStyle(size: 72, line: 1.3, horizontal: 20, vertical: 10,
                                     left: 20, right: 20, top: 10, bottom: 10, position: 40)

    var font: NSFont {
        let fallback = NSFont.systemFont(ofSize: size, weight: weight.native)
        guard !family.isEmpty else { return fallback }
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: family, .traits: [NSFontDescriptor.TraitKey.weight: weight.native.rawValue]
        ])
        return NSFont(descriptor: descriptor, size: size) ?? fallback
    }

    // Margins and reading position are percentages of the original viewport,
    // not of the remaining text area. Width limiting centers inside the margins.
    func column(in size: CGSize) -> CGRect {
        let x = size.width * (independent ? left : horizontal) / 100
        let y = size.height * (independent ? top : vertical) / 100
        let available = max(1, size.width - x - size.width * (independent ? right : horizontal) / 100)
        let width = maxWidth > 0 ? min(available, maxWidth) : available
        let height = max(1, size.height - y - size.height * (independent ? bottom : vertical) / 100)
        return CGRect(x: x + (available - width) / 2, y: y, width: width, height: height)
    }

    func anchor(in size: CGSize, rowHeight: CGFloat) -> CGFloat {
        let rect = column(in: size)
        let inset = min(rowHeight, rect.height) / 2
        return min(rect.height - inset, max(inset, size.height * position / 100 - rect.minY))
    }
}

@Observable final class PresentationSettings {
    static let shared = PresentationSettings()
    static let factoryName = "Elgato Prompter"
    private let defaults: UserDefaults
    private let key = "presentationStyles.v1"

    private struct Snapshot: Codable {
        var profiles: [String: ReadingStyle] = [:]
        var presets: [String: ReadingStyle] = [:]
    }

    private var snapshot: Snapshot {
        didSet {
            if let data = try? JSONEncoder().encode(snapshot) { defaults.set(data, forKey: key) }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        snapshot = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode(Snapshot.self, from: $0)
        } ?? Snapshot()
    }

    subscript(_ mode: Presentation) -> ReadingStyle {
        get { snapshot.profiles[mode.rawValue] ?? mode.defaults }
        set { snapshot.profiles[mode.rawValue] = newValue }
    }

    var presets: [String: ReadingStyle] { snapshot.presets }

    func save(_ style: ReadingStyle?, named name: String) {
        guard !name.isEmpty, name != Self.factoryName else { return }
        snapshot.presets[name] = style
    }

    func resetProfiles() { snapshot.profiles.removeAll() }
}
