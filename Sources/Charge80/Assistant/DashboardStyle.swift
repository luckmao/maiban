import SwiftUI

enum AssistantPage: String, CaseIterable, Identifiable {
    case home = "仪表盘", battery = "电池管理", menu = "菜单栏管理", settings = "设置"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .home: return "square.grid.2x2.fill"
        case .battery: return "battery.75percent"
        case .menu: return "menubar.rectangle"
        case .settings: return "gearshape"
        }
    }
}

extension Theme {
    var cpu: Color {
        switch self {
        case .glass: return Color(0x4663EB)
        case .carbon: return Color(0xFF8851)
        case .pearl: return Color(0x1179D2)
        case .forest: return Color(0x237D63)
        case .liquid: return .adaptive(0x0067CF,0x75BDFF)
        }
    }
    var ram: Color {
        switch self {
        case .glass: return Color(0x8761DF)
        case .carbon: return Color(0xB399FC)
        case .pearl: return Color(0x795BC6)
        case .forest: return Color(0x877045)
        case .liquid: return .adaptive(0x6848C6,0xC6AAFF)
        }
    }
    var disk: Color {
        switch self {
        case .glass: return Color(0x089890)
        case .carbon: return Color(0x56D1C2)
        case .pearl: return Color(0x07865F)
        case .forest: return Color(0x42789B)
        case .liquid: return .adaptive(0x007568,0x50DFCA)
        }
    }
    var good: Color { self == .liquid ? .adaptive(0x006B50,0x58E3B4) : dark ? Color(0x61D3B2) : Color(0x087655) }
    var radius: CGFloat { self == .liquid ? 24 : dark ? 14 : 19 }
    var foregroundOnTint: Color { dark ? Color(0x17191D) : .white }
}

struct StudioBackdrop: View {
    let theme: Theme
    var window = false
    var body: some View {
        ZStack {
            switch theme {
            case .liquid: LiquidBackdrop(placement:window ? .window : .swatch)
            case .glass:
                LinearGradient(colors: [Color(0xEBE3FF), Color(0xD8E7FF), Color(0xCAD6FC)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(0xAAEFFF), .clear], center: .topTrailing, startRadius: 0, endRadius: 440)
                RadialGradient(colors: [Color(0xC8B9FA), .clear], center: .bottomLeading, startRadius: 0, endRadius: 480)
                RadialGradient(colors: [Color(0xFAEAFE).opacity(0.85), .clear], center: .init(x: 0.36,y: 0.55), startRadius: 0,endRadius: 350)
                PlotCanvas(theme) { context, size in
                    for i in 0..<3 {
                        let w = size.width, h = size.height, t = CGFloat(i) * 64
                        var line = Path()
                        line.move(to: .init(x: 0,y: h*0.4+t))
                        line.addCurve(to: .init(x: w, y: h*0.24+t), control1:.init(x:w*0.5,y:h*1.3+t),
                                      control2:.init(x:w*0.75,y:-h*0.2+t))
                        context.stroke(line, with: .color(.white.opacity(0.46)), lineWidth: 1)
                        line.addLine(to:.init(x:w,y:h))
                        line.addLine(to:.init(x:0,y:h))
                        line.closeSubpath()
                        context.fill(line, with: .linearGradient(Gradient(colors: [.white.opacity(0.22),.clear]),
                                                                     startPoint:.init(x:0,y:h*0.35),endPoint:.init(x:w*0.5,y:h)))
                    }
                }
            case .carbon: Color(0x17181B)
            case .pearl: Color(0xF2F5F9)
            case .forest:
                LinearGradient(colors:[Color(0xE6EDDF),Color(0xF8F4E6),Color(0xE1EDE2)],
                               startPoint:.topLeading,endPoint:.bottomTrailing)
            }
        }.allowsHitTesting(false)
    }
}

private struct StudioSurface: ViewModifier {
    let theme: Theme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius,style:.continuous)
        content.background {
            if theme == .liquid {
                LiquidSurface(radius:theme.radius)
            } else {
                shape.fill(theme.dark ? Color(0x24252A) : Color.white.opacity(theme == .glass ? 0.79 : 0.94))
                    .overlay(shape.strokeBorder(theme == .glass ? Color.white.opacity(0.92) : theme.palette.border, lineWidth: 1))
                    .shadow(color: Color(0x34486E).opacity(theme == .glass ? 0.07 : 0.035), radius: 9,y: 4)
            }
        }
    }
}

extension View {
    func studioSurface(_ theme: Theme) -> some View { modifier(StudioSurface(theme: theme)) }
}

struct SectionTitle: View {
    let name: String
    let icon: String
    let tint: Color
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size:15,weight:.medium)).foregroundStyle(tint).frame(width: 19)
            Text(name).font(.system(size:14,weight:.semibold))
        }
    }
}

enum Resource: String, CaseIterable, Identifiable {
    case cpu = "CPU 使用率", memory = "内存使用率", disk = "磁盘使用率"
    var id: Self { self }
    var icon: String {
        switch self { case .cpu: return "cpu"; case .memory: return "memorychip"; case .disk: return "internaldrive" }
    }
    func fraction(_ s: MachineSample?) -> Double? {
        switch self { case .cpu: return s?.cpu?.total; case .memory: return s?.ram?.fraction; case .disk: return s?.disk?.fraction }
    }
    func tint(_ t: Theme) -> Color {
        switch self { case .cpu: return t.cpu; case .memory: return t.ram; case .disk: return t.disk }
    }
    func caption(_ sample: MachineSample?) -> String {
        switch self {
        case .cpu:
            guard let cpu = sample?.cpu else { return "正在采样" }
            return String(format: "用户 %.0f%%   ·   系统 %.0f%%", cpu.user*100,cpu.system*100)
        case .memory:
            guard let ram = sample?.ram else { return "暂无读数" }
            return String(format: "已用 %.1f / %.0f GB", ram.used / 1073741824, ram.total / 1073741824)
        case .disk:
            guard let disk = sample?.disk else { return "暂不可用" }
            return String(format: "可用 %.1f / %.0f GB", disk.free / 1e9,disk.total / 1e9)
        }
    }
    var help: String {
        switch self {
        case .cpu: return "全部处理器核心在相邻两次采样间的平均使用率"
        case .memory: return "已用内存估算，包含应用、不可分页和压缩内存，不含可清除的页"
        case .disk: return "启动磁盘数据卷的实际可用容量，不计可清除空间"
        }
    }
}

struct ResourceDial: View {
    private struct Drawing: Equatable {
        let resource: Resource
        let theme: Theme
        let fraction: Double?
        let compact: Bool
    }

    let resource: Resource
    let sample: MachineSample?
    let theme: Theme
    var compact = false
    var body: some View {
        let fraction = resource.fraction(sample)
        let text = fraction.map { "\(Int(($0 * 100).rounded()))" } ?? "—"
        return ZStack {
            PlotCanvas(Drawing(resource: resource, theme: theme, fraction: fraction, compact: compact), paint: draw)
            HStack(alignment:.firstTextBaseline,spacing:1) {
                Text(text).font(.system(size:compact ? 21 : 30,weight:.bold,design:theme.design)).monospacedDigit()
                if fraction != nil { Text("%").font(.system(size:compact ? 10 : 14,weight:.semibold,design:theme.design)) }
            }.offset(y:compact ? 3 : 8)
        }
        .frame(width:compact ? 95 : 140,height:compact ? 72 : 114)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(resource.rawValue + " " + text + (fraction != nil ? "%" : ""))
    }

    private func draw(_ context: PlotContext, _ size: CGSize) {
        let tint = resource.tint(theme)
        let fraction = resource.fraction(sample)
        let c = CGPoint(x: size.width / 2,y: size.height * 0.56)
        let radius = min(size.width * 0.42,size.height * 0.47)
        let stroke = radius * 0.185
        func arc(_ end: Double) -> Path {
            var path = Path()
            path.addArc(center:c, radius:radius, startAngle:.degrees(135),
                        endAngle:.degrees(135 + 270 * end), clockwise:false)
            return path
        }
        let style = StrokeStyle(lineWidth:stroke,lineCap:.round)
        context.stroke(arc(1),with:.color(tint.opacity(theme.dark ? 0.17 : 0.125)),style:style)
        if !compact {
            for i in 0...40 {
                let a: Double = (135.0 + 6.75 * Double(i)) * Double.pi / 180.0
                let major = i.isMultiple(of: 5)
                func point(_ d: Double) -> CGPoint { CGPoint(x:c.x+d*cos(a),y:c.y+d*sin(a)) }
                var mark = Path()
                mark.move(to:point(radius-10))
                mark.addLine(to:point(radius - (major ? 15 : 12.4)))
                context.stroke(mark,with:.color(tint.opacity(major ? 0.47 : 0.22)),lineWidth:major ? 1.45 : 0.85)
            }
        }
        if let fraction, fraction > 0 {
            let a: Double = (135 + 270*fraction) * Double.pi/180
            let stop = CGPoint(x:c.x + radius*CGFloat(cos(a)),y:c.y + radius*CGFloat(sin(a)))
            let highlight = theme.dark ? tint : tint.opacity(0.64)
            context.stroke(arc(fraction),with:.linearGradient(Gradient(colors:[highlight,tint]),
                startPoint:.init(x:0,y:size.height),endPoint:.init(x:c.x*1.48,y:c.y*0.48)),style:style)
            let d = stroke * 0.45
            context.fill(Path(ellipseIn: .init(x:stop.x-d/2,y:stop.y-d/2,width:d,height:d)),with:.color(.white))
        }
    }
}

/// Use neutral ink for the mark, independent of the active theme's accent.
struct MaiEmblem: View {
    let side: CGFloat
    let theme: Theme
    var body: some View {
        Image(nsImage:MaiMark.image).renderingMode(.template)
            .resizable().interpolation(.high).frame(width:side,height:side)
            .foregroundStyle(theme == .liquid ? theme.palette.ink : theme.dark ? Color.white.opacity(0.95) : Color.black.opacity(0.85))
            .accessibilityHidden(true)
    }
}
