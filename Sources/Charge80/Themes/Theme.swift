import SwiftUI

extension Color {
    init(_ rgb: Int) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

/// Stable identifiers keep the selection independent of translations and menu order.
enum Theme: String, CaseIterable, Identifiable {
    case pearl, carbon, glass, forest, liquid

    static let preferenceKey = "appearanceTheme"
    static let initial = Theme.glass
    var id: Self { self }

    static func saved(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? initial
    }

    var title: String {
        switch self {
        case .pearl: return "A · 原生极简"
        case .carbon: return "B · 石墨仪表"
        case .glass: return "C · 极光玻璃"
        case .forest: return "D · 青山晨雾"
        case .liquid: return "E · 液态玻璃"
        }
    }
    var icon: String {
        switch self {
        case .pearl: return "circle.dashed"
        case .carbon: return "gauge.with.dots.needle.67percent"
        case .glass: return "square.stack.3d.up"
        case .forest: return "leaf"
        case .liquid: return "drop.circle"
        }
    }

    struct Palette {
        let ink, muted, accent, border, background: Color
        init(_ text: Int, _ secondary: Int, _ tint: Int, _ edge: Int, _ base: Int) {
            ink = Color(text)
            muted = Color(secondary)
            accent = Color(tint)
            border = Color(edge)
            background = Color(base)
        }
        static let liquid = Palette()
        private init() {
            ink = .adaptive(0x101923,0xF5F8FE)
            muted = .adaptive(0x3D4D60,0xC6D0DE)
            accent = .adaptive(0x0057BD,0x78C5FF)
            border = .adaptive(0x273547,0xE1EFFF).opacity(0.14)
            background = .adaptive(0xE6EDF6,0x141923)
        }
    }
    var palette: Palette {
        switch self {
        case .pearl: return Palette(0x151C25, 0x5F6977, 0x007F58, 0xE4E8ED, 0xFFFFFF)
        case .carbon: return Palette(0xFAF9F5, 0xAAACB2, 0xFF823D, 0x383A3F, 0x202125)
        case .glass: return Palette(0x172550, 0x475A82, 0x454ECC, 0xBBC6EB, 0xE6EEFF)
        case .liquid: return .liquid
        case .forest: return Palette(0x183E32, 0x536D60, 0x205B42, 0xDCE2D9, 0xFAFAF4)
        }
    }
    var dark: Bool { self == .carbon }
    var design: Font.Design { dark ? .monospaced : .rounded }
    var warning: Color { self == .liquid ? .adaptive(0x984300,0xFFB06E) : dark ? Color(0xFFAC78) : Color(0x9E410C) }
}

extension SensorGroup {
    var symbol: String {
        switch self {
        case .battery: return "battery.75percent"
        case .cpu: return "cpu"
        case .gpu: return "square.3.layers.3d"
        }
    }
    func tint(_ theme: Theme) -> Color {
        if theme == .liquid {
            switch self {
            case .battery: return theme.good
            case .cpu: return theme.cpu
            case .gpu: return theme.ram
            }
        }
        switch self {
        case .battery: return theme == .forest ? Color(0x367C51) : Color(0x049D71)
        case .cpu: return theme == .forest ? Color(0x217770) : Color(0x3273DF)
        case .gpu: return theme == .forest ? Color(0x987025) : Color(0x935AD5)
        }
    }
}

struct PanelPress: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .opacity(!enabled ? 0.52 : configuration.isPressed ? 0.54 : over ? 0.78 : 1)
            .onHover { over = $0 }
    }
}
