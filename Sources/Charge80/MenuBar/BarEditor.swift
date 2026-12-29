import SwiftUI

private struct BarFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private extension View {
    func barFrame(_ name: String) -> some View {
        background(GeometryReader { geometry in
            Color.clear.preference(key: BarFrames.self, value: [name: geometry.frame(in: .named("layout"))])
        })
    }
}

struct BarEditor: View {
    @ObservedObject var bar: BarManager
    @ObservedObject var model: ChargeModel
    @ObservedObject private var art: BarArtwork
    let embedded: Bool

    init(bar: BarManager, model: ChargeModel, embedded: Bool = false) {
        self.bar = bar
        self.model = model
        self.art = bar.artwork
        self.embedded = embedded
    }

    @State private var frames: [String: CGRect] = [:]
    @State private var dragging: BarItem?
    @State private var point: CGPoint = .zero
    @State private var hovered: BarItem?
    @State private var spot: BarStrip.Insertion?
    @AppStorage("menuMetric") private var metric = MenuMetric.cpu
    private var theme: Theme { model.theme }
    private var colors: Theme.Palette { theme.palette }
    private var darkStrip: Bool { art.thumbnails.isEmpty ? true : art.usesDarkStrip }
    private var stripInk: Color { darkStrip ? .white : Color(0x18233B) }
    private var statusText: String {
        if bar.blocked { return "其他工具正在管理菜单栏" }
        if !bar.enabled { return "打开开关即可管理隐藏区" }
        if !bar.ready || bar.busy { return "正在同步菜单栏…" }
        return bar.expanded ? "已展开" : "已收起"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: embedded ? 17 : 13) {
            heading
            VStack(alignment:.leading,spacing:16) {
                guidance
                lane(hidden:false)
                lane(hidden:true)
                permissionLine
            }
            .padding(.horizontal,14).padding(.vertical,16)
            .background { plate }
            if embedded { Spacer(minLength:0) }
            Text("展开与收起").font(.system(size:14,weight:.semibold))
                .padding(.leading,4).padding(.bottom,-7)
            options
        }
        .padding(.horizontal,24).padding(.top,embedded ? 29 : 18).padding(.bottom,23)
        .frame(width:760, height:embedded ? AssistantWindow.size.height : nil, alignment:.top)
        .coordinateSpace(name:"layout")
        .onPreferenceChange(BarFrames.self) { if frames != $0 { frames = $0 } }
        .overlay { dragOverlay }
        .foregroundStyle(colors.ink)
        .font(.system(size:13))
        .tint(colors.accent)
        .background { if !embedded { StudioBackdrop(theme:theme) } }
        .themeScheme(theme)
        .onDisappear { clearDrag() }
    }

    private var heading: some View {
        HStack(spacing:12) {
            Text("菜单栏管理").font(.system(size:23,weight:.bold))
            HStack(spacing:5) {
                Circle().fill(bar.ready ? theme.good : colors.muted).frame(width:6,height:6)
                Text(statusText).foregroundStyle(colors.muted).font(.system(size:12))
            }
            Spacer()
            if bar.active {
                Button { bar.setExpanded(!bar.expanded,showShelf:true) } label: {
                    Label(bar.expanded ? "收起隐藏区" : "展开隐藏区",
                          systemImage:bar.expanded ? "chevron.right" : "chevron.left")
                        .font(.system(size:13,weight:.medium))
                        .padding(.horizontal,13).frame(height:31)
                        .foregroundStyle(colors.accent)
                        .background(colors.accent.opacity(0.10),in:Capsule())
                }.disabled(!bar.ready || bar.busy)
                Divider().frame(height:18)
            }
            Toggle("启用",isOn:Binding(get:{bar.enabled},set:bar.setEnabled))
                .toggleStyle(.switch).controlSize(.small).disabled(bar.busy)
        }.buttonStyle(PanelPress()).frame(height:36)
    }

    private var guidance: some View {
        HStack(spacing:8) {
            Image(systemName:bar.notice == nil ? "hand.draw" : "info.circle")
                .foregroundStyle(colors.accent).font(.system(size:15))
            Group {
                if bar.blocked { Text("其他菜单栏工具正在运行，退出后自动恢复分区。") }
                else if let notice = bar.notice { Text(notice) }
                else if !bar.enabled { Text("启用后，可以把不常用的图标拖进隐藏区。") }
                else if let dragging {
                    Text(spot.map { $0.hidden ? "松开移到隐藏区" : "松开移到常显区" } ?? "松开取消移动")
                        + Text("    ·    \(dragging.label)")
                }
                else { Text("拖动图标排序，跨区拖动或双击切换分区。右键查看更多操作。") }
            }
            .lineLimit(2).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
            if bar.ready && !bar.layout.leadingOverflow.isEmpty {
                let count = bar.layout.leadingOverflow.count
                Button { bar.foldOverflow() } label: {
                    Label("收起放不下的 \(count) 项",systemImage:"arrow.down.to.line.compact")
                        .foregroundStyle(colors.accent).fontWeight(.medium)
                }.buttonStyle(PanelPress()).disabled(bar.busy)
                    .help("将" + bar.layout.leadingOverflow.map(\.label).joined(separator:"、") + "一起移入隐藏区，其他图标顺序不变。")
            }
        }.foregroundStyle(colors.muted).font(.system(size:12)).frame(height:24)
    }

    private func lane(hidden: Bool) -> some View {
        let items = hidden ? bar.layout.hidden : bar.layout.visible
        let rows = BarStrip.rows(items)
        let lines = min(2,rows.count)
        let interested = spot?.hidden == hidden
        return VStack(spacing:8) {
            HStack(spacing:7) {
                Text(hidden ? "隐藏区" : "常显区").font(.system(size:14,weight:.semibold))
                Text("\(items.count)").font(.system(size:11,weight:.semibold,design:.rounded))
                    .padding(.horizontal,6).frame(height:17)
                    .foregroundStyle(colors.muted).background(colors.muted.opacity(0.09),in:Capsule())
                if let hovered, items.contains(where:{ $0.id == hovered.id }) {
                    Text(description(hovered,hidden:hidden)).lineLimit(1).foregroundStyle(colors.muted)
                } else if !hidden && !bar.layout.overflow.isEmpty {
                    Text("\(bar.layout.overflow.count) 项未在顶部显示").foregroundStyle(colors.muted)
                }
                Spacer(minLength:5)
                if bar.ready {
                    Button { bar.adjust(by:hidden ? -1 : 1) } label: {
                        Label(hidden ? "移出最右一项" : "收起最左一项", systemImage:hidden ? "arrow.up" : "arrow.down")
                    }.buttonStyle(PanelPress()).foregroundStyle(colors.accent)
                        .disabled(bar.busy || (hidden ? items.last : items.first)?.movable != true)
                        .help((hidden ? items.last : items.first).map { (hidden ? "移出 " : "收起 ") + $0.label } ?? "当前没有图标")
                }
            }.font(.system(size:12)).frame(height:20).padding(.horizontal,2)
            Group {
                if rows.count > lines {
                    ScrollView(.vertical) { buttons(rows,hidden:hidden) }.scrollIndicators(.visible)
                } else { buttons(rows,hidden:hidden) }
            }
            .frame(width:BarStrip.editorWidth,height:CGFloat(lines)*46)
            .padding(.vertical,5)
            .barFrame(hidden ? "hide" : "show")
            .background { BarStripBackground(theme:theme,dark:darkStrip) }
            .overlay {
                if interested {
                    RoundedRectangle(cornerRadius:12,style:.continuous)
                        .strokeBorder(stripInk.opacity(0.76),lineWidth:2).padding(2)
                        .allowsHitTesting(false)
                }
                if items.isEmpty {
                    Label(bar.ready ? "拖到这里隐藏" : "启用后可管理分区",systemImage:"plus.circle.dashed")
                        .foregroundStyle(stripInk.opacity(0.78)).font(.system(size:12)).allowsHitTesting(false)
                }
            }
        }
    }

    private func buttons(_ rows: [[BarItem]], hidden: Bool) -> some View {
        VStack(spacing:0) {
            ForEach(rows.indices,id:\.self) { n in
                HStack(spacing:0) {
                    Spacer(minLength:0)
                    ForEach(rows[n]) { item in
                        tile(item, hidden:hidden)
                    }
                }.frame(width:BarStrip.editorWidth-16,height:46)
                    .overlay(alignment:.top) {
                        if n > 0 { Rectangle().fill(stripInk.opacity(0.14)).frame(height:1) }
                    }
            }
        }.frame(width:BarStrip.editorWidth)
    }

    private func description(_ item: BarItem, hidden: Bool) -> String {
        var parts = [item.label]
        if !hidden && !item.onScreen { parts.append("顶部未显示") }
        if item.isBadge || item.isHandle { parts.append("在设置中更改显示方式") }
        else if !item.movable { parts.append("固定") }
        if art.sampled && art.thumbnail(for:item) == nil && !item.belongsToAssistant {
            parts.append("替代图标")
        }
        return parts.joined(separator:" · ")
    }

    private func artwork(_ item: BarItem) -> some View {
        BarLiveGlyph(item:item, theme:theme, image:art.thumbnail(for:item), dark:darkStrip,
                     title:metric.title(percent:model.percent,sample:model.latest))
    }

    private func tile(_ item: BarItem, hidden: Bool) -> some View {
        let hint = description(item,hidden:hidden)
        let content = artwork(item)
            .background(stripInk.opacity(hovered?.id == item.id ? 0.15 : 0),in:RoundedRectangle(cornerRadius:8))
            .overlay(alignment:.bottom) {
                if !hidden && !item.onScreen {
                    Capsule().fill(stripInk.opacity(0.65)).frame(width:7,height:2).offset(y:1)
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(hint)
            .help(hint)
            .onHover { inside in
                if inside { hovered = item }
                else if hovered?.id == item.id { hovered = nil }
            }
        return Group {
            if item.movable && bar.ready {
                content.highPriorityGesture(sortGesture(item))
                    .simultaneousGesture(TapGesture(count:2).onEnded { changeGroup(item,hidden:hidden) })
                    .contextMenu { actions(item,hidden:hidden) }
            } else { content }
        }
        .barFrame(String(item.id))
        .opacity(dragging?.id == item.id ? 0.25 : 1)
    }

    private func changeGroup(_ item: BarItem, hidden: Bool) {
        _ = bar.drop(item.id,before:hidden ? bar.layout.visible.first?.id : nil,hidden:!hidden)
    }

    @ViewBuilder private func actions(_ item: BarItem, hidden: Bool) -> some View {
        Button(hidden ? "移至常显区" : "移至隐藏区") { changeGroup(item,hidden:hidden) }
        let items = hidden ? bar.layout.hidden : bar.layout.visible
        if let i = items.firstIndex(where:{ $0.id == item.id }) {
            if i > 0 {
                Button("左移一位") { _ = bar.drop(item.id,before:items[i-1].id,hidden:hidden) }
            }
            if i+1 < items.count && items[i+1].movable {
                Button("右移一位") {
                    _ = bar.drop(item.id,before:i+2 < items.count ? items[i+2].id : nil,hidden:hidden)
                }
            }
        }
        if !item.isSystem && !item.isInput {
            Divider()
            Button("打开" + item.label) { bar.launch(item) }
        }
    }

    private func destination(at position: CGPoint) -> BarStrip.Insertion? {
        for hidden in [true,false] {
            if let slot = BarStrip.insertion(at:position,hidden:hidden,
                    items:hidden ? bar.layout.hidden : bar.layout.visible,frames:frames) { return slot }
        }
        return nil
    }

    private func clearDrag() {
        dragging = nil
        bar.dragging = false
        spot = nil
        hovered = nil
    }

    private func sortGesture(_ item: BarItem) -> some Gesture {
        DragGesture(minimumDistance:4,coordinateSpace:.named("layout"))
            .onChanged { event in
                guard !bar.busy else { return }
                bar.dragging = true
                dragging = item
                point = event.location
                spot = destination(at:point)
            }.onEnded { event in
                defer { clearDrag() }
                guard !bar.busy, dragging?.id == item.id, let end = destination(at:event.location) else { return }
                _ = bar.drop(item.id,before:end.before,hidden:end.hidden)
            }
    }

    @ViewBuilder private var dragOverlay: some View {
        if let dragging {
            if let spot {
                Capsule().fill(stripInk).frame(width:3,height:32)
                    .position(spot.marker).allowsHitTesting(false)
            }
            artwork(dragging).padding(.horizontal,4)
                .background { BarStripBackground(theme:theme,dark:darkStrip) }
                .overlay { RoundedRectangle(cornerRadius:11).strokeBorder(stripInk.opacity(0.5)) }
                .shadow(color:.black.opacity(0.21),radius:5,y:3)
                .position(x:point.x,y:point.y-25).allowsHitTesting(false)
        }
    }

    private var permissionLine: some View {
        HStack(spacing:8) {
            if art.permitted {
                let n = bar.layout.all.filter { art.thumbnail(for:$0) != nil }.count
                Image(systemName:"menubar.rectangle")
                Text(art.sampled ? "原始图标 \(n)/\(bar.layout.all.count)" : "正在读取菜单项…")
                    .monospacedDigit()
                    .help("仅在布局或快捷面板打开时读取菜单项，不保存图像。未能读取时使用替代图标。")
            } else {
                Button("显示原始图标…") { PermissionGuide.shared.present(.screen) }.foregroundStyle(colors.accent)
                    .help("需允许麦伴读取屏幕。只在本机读取菜单项窗口，不录音、不保存、不上传。")
                Text("当前用替代图标，数字和网速可能缺失。")
            }
            Spacer(minLength:0)
            if bar.active && !bar.authorized {
                Button("开启辅助功能以拖动…") { PermissionGuide.shared.present(.accessibility) }.foregroundStyle(colors.accent)
            } else if bar.ready {
                Text("也可以按住 ⌘ 直接拖动顶部图标")
            }
        }.font(.system(size:12)).foregroundStyle(colors.muted).buttonStyle(PanelPress()).frame(height:18)
    }

    private func option(_ title: String, _ symbol: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 19).foregroundStyle(colors.accent)
            Text(title)
            Spacer()
            Toggle(title, isOn: isOn).labelsHidden()
        }.frame(width: 310)
    }

    private var options: some View {
        VStack(spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "timer").frame(width: 19).foregroundStyle(colors.accent)
                Text("自动收起")
                Text("指针停在菜单栏或快捷面板上时延后收起")
                    .font(.system(size: 12)).foregroundStyle(colors.muted).padding(.leading, 6)
                Spacer()
                Picker("自动收起", selection: $bar.interval) {
                    ForEach(BarManager.intervals, id: \.self) { seconds in
                        Text(seconds == 0 ? "永不" : "\(seconds) 秒后").tag(seconds)
                    }
                }.labelsHidden().frame(width: 114)
            }
            Divider()
            HStack(spacing: 27) {
                option("展开时显示快捷面板", "rectangle.stack", isOn: $bar.shelfEnabled)
                    .help("一并显示隐藏区和顶部放不下的项目。")
                Divider().frame(height: 18)
                option(bar.keyboardOnly ? "唤出麦伴  ⌃ ⌥ M" : "快捷键  ⌃ ⌥ M", "keyboard",
                       isOn: Binding(get: { bar.keyboardOnly || bar.hotkey },set: bar.setHotkey))
                    .disabled(bar.keyboardOnly)
                    .help(bar.keyboardOnly ? "全部隐藏时保留快捷键，用于打开仪表盘" : "使用 Control + Option + M 展开或收起隐藏区")
            }
        }
        .toggleStyle(.switch).controlSize(.small)
        .padding(.horizontal, 18).padding(.vertical, embedded ? 19 : 14)
        .background { plate }
        .disabled(!bar.active)
    }

    @ViewBuilder private var plate: some View {
        if theme == .liquid {
            LiquidSurface(radius:theme.radius)
        } else {
            RoundedRectangle(cornerRadius: 18,style: .continuous)
            .fill(theme.dark ? Color(0x2A2B30) : Color.white.opacity(theme == .glass ? 0.72 : 0.94))
            .overlay {
                RoundedRectangle(cornerRadius: 18,style: .continuous)
                    .strokeBorder(theme == .glass ? Color.white.opacity(0.85) : colors.border, lineWidth: 1)
            }
        }
    }
}
