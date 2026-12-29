import SwiftUI

/// Both presentations use the same preferences and the same live charge/temperature model.
struct ChargePanel: View {
    @ObservedObject var model: ChargeModel
    let kind: ChargeModel.PanelKind
    var goBack: (() -> Void)?
    var showWindow: (() -> Void)?
    var showBarEditor: (() -> Void)?
    @AppStorage("menuMetric") private var menuMetric = MenuMetric.cpu
    @AppStorage("trendMetric") var metric = SensorGroup.cpu
    @State var detail: SensorGroup?
    @State private var showError = false

    static let size = CGSize(width: 392, height: 568)
    var theme: Theme { model.theme }
    var ink: Color { theme.palette.ink }
    var faint: Color { theme.palette.muted }
    var accent: Color { theme.palette.accent }
    var border: Color { theme.palette.border }
    var hairline: some View { Rectangle().fill(border).frame(height: 0.8) }
    var status: BatteryStatus? { model.status }
    var canControl: Bool { status?.compatibility.chargingControl == true }
    var selectedLimit: Int? {
        guard canControl, let status, status.configuration.enabled else { return nil }
        return status.configuration.upperLimitPercent
    }
    var markerLimit: Int? { status?.isFullOnce == true ? nil : selectedLimit }
    var fraction: CGFloat { CGFloat(min(100, max(0, model.percent ?? 0))) / 100 }
    var headline: String { status?.headline ?? (model.busy ? "正在读取" : "限充状态未确认") }
    var sourceTitle: String { status?.powerSource ?? "供电状态未知" }
    var stateText: String { status == nil ? headline : sourceTitle + " · " + headline }
    var stateIcon: String {
        guard canControl, let status else { return "exclamationmark.triangle.fill" }
        if status.isFullOnce || status.battery.state == "charging" { return "bolt.fill" }
        if !status.configuration.enabled { return "pause.circle.fill" }
        return "checkmark.shield.fill"
    }
    var stateTint: Color { canControl ? accent : theme.warning }
    var stateHelp: String {
        guard let status else { return "等待后台确认限充状态" }
        let watts = status.battery.chargeRateWatts
        return status.detail + (watts == 0 ? "" : String(format: " 电池功率 %.1f W", abs(watts)))
    }

    var body: some View {
        Group {
            switch theme {
            case .pearl: pearl
            case .carbon: carbon
            case .glass: glass
            case .forest: forest
            case .liquid: liquid
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .font(.system(size: 13)).foregroundStyle(ink)
        .background { if theme != .liquid { theme.palette.background } }
        .clipped()
        .buttonStyle(PanelPress())
        .popover(item: $detail) { sensor in
            TemperatureDetail(model: model, group: sensor)
        }
        .themeScheme(theme)
    }

    var header: some View {
        HStack(spacing: 8) {
            if let goBack {
                Button(action: goBack) {
                    Image(systemName:"chevron.left").frame(width:24,height:24)
                }.accessibilityLabel("返回仪表盘").help("返回仪表盘")
            } else { brand.accessibilityHidden(true) }
            Text("电池管理").font(.system(size: 16, weight: .semibold))
            Spacer()
            if let error = model.error {
                Button { showError.toggle() } label: {
                    Label("查看详情", systemImage: "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(theme.warning)
                }.help(error)
                    .popover(isPresented: $showError) {
                        Text(error).font(.callout).textSelection(.enabled).frame(width: 290).padding(16)
                    }
            } else if let date = model.latest?.time {
                Text(date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
                    .font(.system(size: 11, weight: .medium, design: theme.design).monospacedDigit())
                    .foregroundStyle(faint).help("最近一次温度和风扇采样")
            }
            Button { model.refresh() } label: {
                Image(systemName: "arrow.clockwise").frame(width: 26, height: 26)
            }.disabled(model.busy).accessibilityLabel("刷新充电与温度数据").help("立即刷新")
            settings
        }.font(.system(size: 15, weight: .medium))
    }

    @ViewBuilder private var brand: some View {
        if theme == .liquid {
            Image(systemName:"bolt.fill").font(.system(size:15,weight:.semibold))
                .foregroundStyle(theme.good).frame(width:26,height:26)
                .background { LiquidSurface(kind:.control,radius:13) }
        } else if theme == .carbon {
            HStack(spacing: 3) {
                ForEach(0..<3) { _ in
                    Rectangle().fill(accent).frame(width: 4.5, height: 15)
                        .transformEffect(.init(a: 1, b: 0, c: -0.3, d: 1, tx: 2, ty: 0))
                }
            }.padding(.trailing, 3)
        } else {
            Image(systemName: theme == .forest ? "leaf.fill" : "bolt.fill")
                .foregroundStyle(theme == .forest ? accent : Color.white)
                .font(.system(size: theme == .forest ? 17 : 15, weight: .semibold))
                .frame(width: theme == .forest ? 18 : 24, height: 24)
                .background {
                    if theme != .forest {
                        RoundedRectangle(cornerRadius: 7).fill(
                            LinearGradient(colors: [theme == .glass ? Color(0x70B0FF) : Color(0x26D49A), accent],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
        }
    }

    private var settings: some View {
        Menu {
            Picker("外观主题", selection: $model.theme) {
                ForEach(Theme.allCases) { choice in
                    Label(choice.title, systemImage: choice.icon).tag(choice)
                }
            }.pickerStyle(.inline)
            Divider()
            if let showBarEditor {
                Button("菜单栏管理…", systemImage: "menubar.rectangle", action: showBarEditor)
            }
            Picker("菜单栏显示", selection: $menuMetric) {
                ForEach(MenuMetric.allCases) { choice in Text(choice.rawValue).tag(choice) }
            }.pickerStyle(.inline)
            Divider()
            if let showWindow {
                Button("打开麦伴", systemImage: "macwindow", action: showWindow)
            }
            if Bundle.main.bundleIdentifier == "local.charge80.app" {
                Toggle("登录时启动界面", isOn: Binding(get: { model.login }, set: model.setLogin))
            } else {
                Text("预览版不更改登录项")
            }
            if let url = Bundle.main.url(forResource: "README", withExtension: "md") {
                Button("使用与开源说明") { NSWorkspace.shared.open(url) }
            }
            Divider()
            Button("退出界面（保留限充后台）") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "gearshape").font(.system(size: 15)).frame(width: 26, height: 26)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("设置").help("设置 · 当前主题 " + theme.title)
    }
}
