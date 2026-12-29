import SwiftUI

struct BarGlyph: View {
    let item: BarItem
    let theme: Theme
    var side: CGFloat = 26

    var body: some View {
        Group {
            if item.isBadge || item.isCharge {
                MaiEmblem(side:side,theme:theme)
            } else if let symbol = item.symbol {
                Image(systemName: symbol).font(.system(size: side * 0.68, weight: .medium))
                    .foregroundStyle(item.isHandle ? theme.palette.accent : theme.palette.ink)
            } else if let image = item.application?.icon {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "app.dashed").font(.system(size: side * 0.68))
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

struct BarShelf: View {
    @ObservedObject var bar: BarManager
    @ObservedObject private var art: BarArtwork
    let theme: Theme
    @State private var hovering: BarItem?

    init(bar: BarManager, theme: Theme) {
        self.bar = bar
        self.art = bar.artwork
        self.theme = theme
    }

    var body: some View {
        let items = bar.layout.shelfItems
        let width = min(680, max(300, items.map(BarStrip.width).reduce(0,+) + 18))
        let rows = BarStrip.rows(items, fitting:width-18)
        let dark = art.usesDarkStrip
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:6) {
                Text(hovering?.label ?? "隐藏与未显示的项目")
                    .lineLimit(1).font(.system(size:13,weight:.medium))
                Spacer()
                Button(action:bar.dashboard) { Image(systemName:"square.grid.2x2") }
                    .accessibilityLabel("仪表盘").help("仪表盘")
                Button(action:bar.settings) { Image(systemName:"gearshape").frame(width:22,height:22) }
                    .accessibilityLabel("菜单栏管理").help("菜单栏管理")
            }.padding(.horizontal,3)
            if !items.isEmpty {
                VStack(spacing:0) {
                    ForEach(rows.indices,id:\.self) { row in
                        HStack(spacing:0) {
                            ForEach(rows[row]) { item in
                                Button { bar.openExtra(item) } label: {
                                    BarLiveGlyph(item:item,theme:theme,image:art.thumbnail(for:item),dark:dark)
                                        .background((dark ? Color.white : .black).opacity(hovering?.id == item.id ? 0.17 : 0),
                                                    in:RoundedRectangle(cornerRadius:7))
                                }
                                .accessibilityLabel(item.label)
                                .help(item.label).onHover { inside in
                                    if inside { hovering = item }
                                    else if hovering?.id == item.id { hovering = nil }
                                }
                            }
                        }.frame(width:width-18,height:44,alignment:.trailing)
                    }
                }.padding(.horizontal,9).padding(.vertical,3)
                    .background { BarStripBackground(theme:theme,dark:dark) }
            } else { Text("所有图标都已在顶部显示。").font(.callout) }
        }
        .buttonStyle(PanelPress())
        .frame(width:width).padding(12)
        .foregroundStyle(theme.palette.ink).background { if theme == .liquid { LiquidBackdrop() } else { theme.palette.background } }
        .themeScheme(theme)
    }
}

struct BarStripBackground: View {
    let theme: Theme
    let dark: Bool

    private var stops: [Color] {
        if !dark { return [Color(0xE6EFF7), Color(0xCEE1F1)] }
        switch theme {
        case .liquid: return [Color(0x39485B),Color(0x25344B)]
        case .glass: return [Color(0x217DA3),Color(0x246698)]
        case .carbon: return [Color(0x42464E),Color(0x353840)]
        case .pearl: return [Color(0x476579),Color(0x374F62)]
        case .forest: return [Color(0x36756C),Color(0x255C56)]
        }
    }

    var body: some View {
        RoundedRectangle(cornerRadius:12,style:.continuous)
            .fill(LinearGradient(colors:stops,startPoint:.topLeading,endPoint:.bottomTrailing))
    }
}

struct BarLiveGlyph: View {
    let item: BarItem
    let theme: Theme
    let image: CGImage?
    let dark: Bool
    var title: String? = nil

    var body: some View {
        let width = BarStrip.width(item)
        let ink: Color = dark ? .white : Color(0x18233B)
        Group {
            if let image {
                Image(decorative:image,scale:2).resizable().interpolation(.high).scaledToFit()
                    .frame(width:min(width+1,item.frame.width),height:min(40,item.frame.height))
            } else if item.isCharge, let title {
                Text(title).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(ink)
            } else if item.isBadge {
                Image(nsImage:MaiMark.statusImage).foregroundStyle(ink)
            } else if let symbol = item.symbol {
                Image(systemName:symbol).font(.system(size:17,weight:.medium)).foregroundStyle(ink)
            } else {
                BarGlyph(item:item,theme:theme,side:24)
            }
        }.frame(width:width,height:40).accessibilityHidden(true)
    }
}
