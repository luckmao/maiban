import SwiftUI

// Keep the system appearance live while the other themes use their own palettes.
private struct ThemeScheme: ViewModifier {
    let theme: Theme
    @Environment(\.colorScheme) private var system
    func body(content:Content) -> some View {
        content.environment(\.colorScheme, theme == .liquid ? system : (theme.dark ? .dark : .light))
    }
}

extension View {
    func themeScheme(_ theme: Theme) -> some View { modifier(ThemeScheme(theme:theme)) }
}

extension Color {
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        func rgb(_ value: Int) -> NSColor {
            NSColor(srgbRed:CGFloat((value >> 16) & 255)/255,
                    green:CGFloat((value >> 8) & 255)/255,blue:CGFloat(value & 255)/255,alpha:1)
        }
        let day = rgb(light), night = rgb(dark)
        return Color(nsColor:NSColor(name:nil) { appearance in
            appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? night : day
        })
    }
}

extension Theme {
    var appearance: NSAppearance? {
        self == .liquid ? nil : NSAppearance(named:dark ? .darkAqua : .aqua)
    }

    @MainActor func apply(to window: NSWindow) {
        window.appearance = appearance
        window.isOpaque = self != .liquid
        window.backgroundColor = self == .liquid ? .clear : NSColor(palette.background)
    }
}

/// One native backdrop per full-sized window. NSPopover already manages its own
/// behind-window material, including the arrow. No images of the desktop are read.
struct WindowFrost: NSViewRepresentable {
    func makeNSView(context:Context) -> NSVisualEffectView {
        let effect = NSVisualEffectView()
        effect.material = .sidebar
        effect.blendingMode = .behindWindow
        effect.state = .active
        return effect
    }
    func updateNSView(_ view:NSVisualEffectView,context:Context) {}
}

private enum OpaqueMaterialKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    // An embedded view can request an opaque base. It can never turn off the
    // user's accessibility preference.
    var solidMaterials: Bool {
        get { accessibilityReduceTransparency || self[OpaqueMaterialKey.self] }
        set { self[OpaqueMaterialKey.self] = newValue }
    }
}

struct LiquidBackdrop: View {
    enum Placement { case window, popover, swatch }
    var placement: Placement = .popover
    @Environment(\.colorScheme) private var scheme
    @Environment(\.solidMaterials) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    private var night: Bool { scheme == .dark }

    var body: some View {
        ZStack {
            if solid || contrast == .increased || placement == .swatch {
                Theme.liquid.palette.background
            } else if placement == .window {
                WindowFrost()
            }
            if !solid && contrast != .increased {
                // Soft light falls across the existing material. Leave the centre
                // clear enough to carry the colour of the desktop through it.
                LinearGradient(colors:night
                    ? [Color(0x141C2A).opacity(0.48), Color(0x0B111C).opacity(0.38)]
                    : [Color(0xF6FAFF).opacity(0.38),Color(0xEAF2FC).opacity(0.22)],
                    startPoint:.topLeading,endPoint:.bottomTrailing)
                GeometryReader { proxy in
                    let extent = max(proxy.size.width,proxy.size.height)
                    RadialGradient(colors:[Color(night ? 0x115269 : 0x6DD5FF).opacity(night ? 0.48 : 0.34),.clear],
                                   center:.init(x:0.99,y:0.01),startRadius:0,endRadius:extent*0.57)
                    RadialGradient(colors:[Color(night ? 0x3C3674 : 0xA29FFF).opacity(night ? 0.42 : 0.30),.clear],
                                   center:.init(x:-0.08,y:0.73),startRadius:0,endRadius:extent*0.65)
                    RadialGradient(colors:[Color(night ? 0x413347 : 0xFFD6C4).opacity(night ? 0.36 : 0.42),.clear],
                                   center:.init(x:0.79,y:1.12),startRadius:0,endRadius:extent*0.44)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Content panes use a quiet film. Reserve the brighter, curved rim for
/// controls, navigation and selection so foreground text stays sharp.
struct LiquidSurface: View {
    enum Kind { case pane, control, selected, primary, track }
    var kind: Kind = .pane
    var radius: CGFloat = 22
    @Environment(\.colorScheme) private var scheme
    @Environment(\.solidMaterials) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    private var night: Bool { scheme == .dark }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius:radius,style:.continuous) }

    private var fill: Color {
        switch kind {
        case .primary: return Color(night ? 0x0965CE : 0x0064D6)
        case .pane: return night ? Color(0x242933).opacity(0.56) : .white.opacity(0.41)
        case .control: return night ? Color(0x303643).opacity(0.66) : .white.opacity(0.50)
        case .selected: return night ? .white.opacity(0.18) : .white.opacity(0.81)
        case .track: return night ? .black.opacity(0.28) : Color(0x3B4E65).opacity(0.095)
        }
    }

    var body: some View {
        let quiet = kind == .pane || kind == .track
        let flat = solid || contrast == .increased
        let bright = kind == .primary ? 0.62 : (night ? 0.38 : 0.94)
        let shine = quiet ? 0.0 : (night || kind == .primary ? 0.105 : 0.32)
        let rim = LinearGradient(stops:[
            .init(color:.white.opacity(bright),location:0.0),
            .init(color:.white.opacity(bright * 0.9),location:0.19),
            .init(color:.white.opacity(bright * 0.20),location:0.49),
            .init(color:.white.opacity(bright * 0.05),location:0.70),
            .init(color:.white.opacity(bright * 0.85),location:1.0)
        ],startPoint:.topLeading,endPoint:.bottomTrailing)
        ZStack {
            if flat { shape.fill(night ? Color(0x24272E) : Color(0xF9FAFC)) }
            shape.fill(fill)
            if !flat && !quiet {
                shape.fill(LinearGradient(stops:[
                    .init(color:.white.opacity(shine),location:0),
                    .init(color:.white.opacity(shine * 0.22),location:0.32),
                    .init(color:.clear,location:0.65),
                    .init(color:.white.opacity(shine * 0.55),location:1)
                ],startPoint:.top,endPoint:.bottom))
                shape.strokeBorder(Color.white.opacity(night ? 0.045 : 0.22),lineWidth:2.2)
            }
            if contrast == .increased {
                shape.strokeBorder(Color.primary.opacity(0.65),lineWidth:1.2)
            } else {
                shape.strokeBorder(rim,lineWidth:quiet ? 0.8 : 1.2)
            }
        }
        .compositingGroup()
        .shadow(color:Color(night ? 0x000000 : 0x254365).opacity(flat || kind == .track ? 0 : quiet ? 0.045 : 0.10),
                radius:quiet ? 9 : 5,y:quiet ? 4 : 2)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct LiquidGauge: View {
    let percent: Int?
    let icon: String
    var diameter: CGFloat = 64
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let value = CGFloat(min(100,max(0,percent ?? 0)))/100
        let green = scheme == .dark ? Color(0x46E4B5) : Color(0x008D69)
        ZStack {
            LiquidSurface(kind:.control,radius:diameter/2)
            Circle().stroke(green.opacity(0.14),lineWidth:diameter*0.085)
                .padding(diameter*0.105)
            if value > 0 {
                Circle().trim(from:0,to:value)
                    .stroke(AngularGradient(colors:[Color(0x19CFBF),green,Color(0x29BE74)],center:.center),
                            style:StrokeStyle(lineWidth:diameter*0.085,lineCap:.round))
                    .padding(diameter*0.105).rotationEffect(.degrees(-90))
            }
            Image(systemName:icon).font(.system(size:diameter*0.32,weight:.semibold))
                .foregroundStyle(Theme.liquid.good)
        }
        .frame(width:diameter,height:diameter).accessibilityHidden(true)
    }
}

extension ChargePanel {
    var liquid: some View {
        VStack(spacing:12) {
            header.padding(.horizontal,4)
            HStack(spacing:16) {
                LiquidGauge(percent:model.percent,icon:status?.battery.state == "charging" ? "bolt.fill" :
                    (status?.charging.pluggedIn == true ? "powerplug.fill" : "battery.75percent"),diameter:78)
                VStack(alignment:.leading,spacing:0) {
                    percent(46)
                    Text(stateText).lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size:13,weight:.medium)).foregroundStyle(faint).help(stateHelp)
                }
                Spacer(minLength:0)
            }.padding(.horizontal,10).frame(height:94)
            controls.padding(15).studioSurface(theme)
            VStack(spacing:11) {
                thermalTitle
                HStack(spacing:4) {
                    ForEach(SensorGroup.allCases) { sensor in
                        let selected = metric == sensor
                        Button { metric = sensor } label: {
                            VStack(spacing:4) {
                                Label(sensor.rawValue,systemImage:sensor.symbol).font(.system(size:12,weight:.medium))
                                number(sensor,size:20)
                            }
                            .foregroundStyle(selected ? accent : ink)
                            .frame(maxWidth:.infinity).frame(height:55)
                            .background { if selected { LiquidSurface(kind:.selected,radius:18) } }
                        }.accessibilityAddTraits(selected ? .isSelected : []).help(sensorHelp(sensor))
                    }
                }.padding(3).background { LiquidSurface(kind:.track,radius:21) }
                selectedTrend
                hairline
                fans
            }.padding(15).studioSurface(theme)
        }
        .padding(.horizontal,15).frame(width:Self.size.width,height:Self.size.height)
        .background {
            if kind == .menu { LiquidBackdrop() } else { LiquidSurface(radius:theme.radius) }
        }
    }
}
