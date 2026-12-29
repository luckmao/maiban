import SwiftUI

@MainActor
final class Navigation: ObservableObject {
    @Published var page: AssistantPage = .home
}

struct AssistantWindow: View {
    @ObservedObject var model: ChargeModel
    @ObservedObject var navigation: Navigation
    let monitor: DeviceMonitor
    let bar: BarManager
    private var theme: Theme { model.theme }
    static let size = CGSize(width:938,height:622)

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width:178)
            Group {
                switch navigation.page {
                case .home:
                    Dashboard(model:model, monitor:monitor, bar:bar, open:route)
                case .battery:
                    BatteryPage(model:model, monitor:monitor) { route(.menu) }
                case .menu:
                    BarEditor(bar:bar,model:model,embedded:true)
                case .settings:
                    SettingsPage(model:model,bar:bar)
                }
            }.frame(width:760,height:Self.size.height)
        }
        .frame(width:Self.size.width,height:Self.size.height)
        .foregroundStyle(theme.palette.ink)
        .tint(theme.palette.accent)
        .buttonStyle(PanelPress())
        .background(StudioBackdrop(theme:theme,window:true))
        .ignoresSafeArea()
        .themeScheme(theme)
    }

    private func route(_ page: AssistantPage) { navigation.page = page }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:11) {
                MaiEmblem(side:43,theme:theme)
                VStack(alignment:.leading,spacing:2) {
                    Text(Product.name).font(.system(size:21,weight:.bold))
                    Text("Mac 小助手").font(.system(size:11,weight:.medium)).foregroundStyle(theme.palette.muted)
                }
            }.padding(.top,47).padding(.leading,10).padding(.bottom,34)
            VStack(spacing:7) {
                ForEach([AssistantPage.home, .battery, .menu]) { page in row(page) }
            }
            Spacer()
            Companion(theme:theme).frame(maxWidth:.infinity).allowsHitTesting(false).accessibilityHidden(true)
            Spacer().frame(height:27)
            Rectangle().fill(theme.palette.muted.opacity(0.18)).frame(height:1).padding(.horizontal,9).padding(.bottom,13)
            row(.settings)
        }.padding(.horizontal,13).padding(.bottom,21)
            .frame(maxHeight:.infinity)
            .background {
                if theme == .liquid {
                    LiquidSurface(kind:.control,radius:25).padding(.vertical,8).padding(.leading,6)
                } else {
                    (theme.dark ? Color(0x202125) : Color.white.opacity(theme == .glass ? 0.5 : 0.58))
                        .overlay(alignment:.trailing) { Rectangle().fill(theme.palette.muted.opacity(0.11)).frame(width:1) }
                }
            }
    }

    private func row(_ page: AssistantPage) -> some View {
        let selected = navigation.page == page
        let ink = selected ? (theme == .liquid ? theme.palette.accent : theme.foregroundOnTint) : theme.palette.ink
        return Button { route(page) } label: {
            HStack(spacing:10) {
                Image(systemName:page.symbol).font(.system(size:16,weight:.medium))
                    .frame(width:23).foregroundStyle(selected ? ink : theme.palette.muted)
                Text(page.rawValue).font(.system(size:14,weight:selected ? .semibold : .medium))
                Spacer(minLength:0)
                if page == .settings {
                    Text("v"+Product.version).font(.system(size:10,weight:.medium,design:.rounded)).opacity(0.75)
                }
            }.padding(.horizontal,12).frame(height:41)
                .foregroundStyle(ink)
                .background {
                    if selected && theme == .liquid {
                        LiquidSurface(kind:.selected,radius:21)
                    } else if selected {
                        let tint = theme.palette.accent
                        RoundedRectangle(cornerRadius:12,style:.continuous)
                            .fill(LinearGradient(colors:[theme == .glass ? theme.cpu : tint,tint],
                                                 startPoint:.topLeading,endPoint:.bottomTrailing))
                            .shadow(color:tint.opacity(0.19),radius:5,y:3)
                    }
                }
        }.accessibilityLabel(page.rawValue).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// A tiny laptop with the same face as the app mark, drawn with the active palette.
private struct Companion: View {
    let theme: Theme
    var body: some View {
        ZStack {
            Ellipse().fill(theme.cpu.opacity(0.17)).frame(width:86,height:12)
                .blur(radius:5).offset(y:42)
            Ellipse().stroke(theme.cpu.opacity(0.24),lineWidth:1)
                .frame(width:148,height:48).rotationEffect(.degrees(-22))
            Ellipse().stroke(theme.ram.opacity(0.16),lineWidth:1)
                .frame(width:139,height:67).rotationEffect(.degrees(25))
            VStack(spacing:-1) {
                RoundedRectangle(cornerRadius:9)
                    .fill(.linearGradient(colors:[theme.cpu.opacity(0.75),theme.ram],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .frame(width:86,height:56)
                    .overlay {
                        RoundedRectangle(cornerRadius:9).strokeBorder(.white.opacity(0.85),lineWidth:3)
                        VStack(spacing:4) {
                            HStack(spacing:19) {
                                Capsule().fill(.white).frame(width:5,height:9)
                                Capsule().fill(.white).frame(width:5,height:9)
                            }
                            Path { p in
                                p.move(to:CGPoint(x:1,y:1))
                                p.addQuadCurve(to:CGPoint(x:14,y:1),control:CGPoint(x:7,y:8))
                            }.stroke(.white,style:.init(lineWidth:2.8,lineCap:.round)).frame(width:15,height:6)
                        }
                    }
                Capsule().fill(.linearGradient(colors:[Color.white,Color(0xB9C4E7)],startPoint:.top,endPoint:.bottom))
                    .frame(width:103,height:7).overlay(alignment:.top) {
                        Capsule().fill(theme.cpu.opacity(0.31)).frame(width:21,height:2)
                    }
            }.rotationEffect(.degrees(-8)).shadow(color:theme.cpu.opacity(0.14),radius:6,y:4)
            Image(systemName:"sparkle").font(.system(size:20)).foregroundStyle(theme.disk).offset(x:49,y:-40)
            Image(systemName:"sparkle").font(.system(size:11)).foregroundStyle(theme.cpu).offset(x:-58,y:-22)
            Circle().fill(theme.ram).frame(width:5,height:5).offset(x:-21,y:-42)
            Circle().fill(theme.disk).frame(width:4,height:4).offset(x:55,y:28)
        }.frame(width:150,height:110)
    }
}
