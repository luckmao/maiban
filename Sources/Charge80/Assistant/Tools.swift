import SwiftUI

struct BatteryPage: View {
    @ObservedObject var model: ChargeModel
    @ObservedObject var monitor: DeviceMonitor
    let openMenu: () -> Void
    private var theme: Theme { model.theme }
    private var facts: BatteryFacts? { monitor.current?.battery }

    var body: some View {
        HStack(spacing:16) {
            ChargePanel(model:model,kind:.window,showBarEditor:openMenu)
                .clipShape(RoundedRectangle(cornerRadius:theme.radius,style:.continuous))
                .overlay {
                    RoundedRectangle(cornerRadius:theme.radius,style:.continuous)
                        .strokeBorder(theme == .glass ? .white.opacity(0.9) : theme.palette.border)
                }
                .shadow(color:.black.opacity(0.05),radius:8,y:4)
            VStack(spacing:16) {
                chargeState
                VStack(alignment:.leading,spacing:0) {
                    SectionTitle(name:"电池信息",icon:"battery.100percent",tint:theme.good)
                        .padding(.bottom,13)
                    fact("循环次数",facts?.cycles.map { "\($0) 次" })
                    fact("满充容量",facts?.nominal.map { "\($0) mAh" })
                    fact("设计容量",facts?.design.map { "\($0) mAh" })
                    fact("电压",facts?.voltage.map { String(format:"%.2f V",$0) })
                    fact("瞬时电流",facts?.current.map { "\($0) mA" })
                    Spacer(minLength:6)
                    Text("满充容量为电池控制器的估算值，随温度和使用情况变化。")
                        .font(.system(size:12)).foregroundStyle(theme.palette.muted).lineSpacing(3)
                        .fixedSize(horizontal:false,vertical:true)
                }.padding(20).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading).studioSurface(theme)
            }
        }.padding(.horizontal,24).frame(width:760,height:568)
    }

    private var chargeState: some View {
        let status = model.status
        return VStack(alignment:.leading,spacing:12) {
            SectionTitle(name:"供电状态",icon:"powerplug",tint:theme.cpu)
            HStack(spacing:11) {
                Image(systemName: status?.charging.pluggedIn == true ? "powerplug.fill" : "battery.75percent")
                    .foregroundStyle(theme.good).font(.system(size:19)).frame(width:39,height:39)
                    .background(theme.good.opacity(0.12),in:Circle())
                VStack(alignment:.leading,spacing:4) {
                    Text(status?.powerSource ?? "状态未确认").font(.system(size:17,weight:.semibold))
                    Text(status?.headline ?? "未获取到限充状态").foregroundStyle(theme.palette.muted)
                }
                Spacer()
                if let watts = status?.battery.chargeRateWatts {
                    Text(String(format:"%.1f W",abs(watts)))
                        .font(.system(size:16,weight:.medium,design:theme.design)).help("电池的充放电功率")
                }
            }.padding(.vertical,4)
            Divider()
            Text(status?.detail ?? "请确认已安装并启动限充后台。")
                .font(.system(size:13)).lineSpacing(4).foregroundStyle(theme.palette.muted)
                .fixedSize(horizontal:false,vertical:true)
        }.padding(20).frame(maxWidth:.infinity).frame(height:199,alignment:.top).studioSurface(theme)
    }

    private func fact(_ name:String,_ value:String?) -> some View {
        VStack(spacing:0) {
            HStack {
                Text(name).foregroundStyle(theme.palette.muted).font(.system(size:13))
                Spacer()
                Text(value ?? "—").font(.system(size:15,weight:.semibold,design:theme.design)).monospacedDigit()
            }.frame(height:44)
            Divider()
        }
    }
}

struct SettingsPage: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var model: ChargeModel
    @ObservedObject var bar: BarManager
    @AppStorage("menuMetric") private var metric = MenuMetric.cpu
    private var theme: Theme { model.theme }
    private var preview: Bool { Bundle.main.bundleIdentifier != "local.charge80.app" }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("设置").font(.system(size:25,weight:.bold))
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    SectionTitle(name:"外观主题",icon:"paintpalette",tint:theme.cpu)
                    Spacer()
                    Text("切换后立即生效并自动保存").font(.system(size:12)).foregroundStyle(theme.palette.muted)
                }
                HStack(spacing:9) {
                    ForEach(Theme.allCases) { option in thumbnail(option) }
                }
            }.padding(.horizontal,20).padding(.vertical,16).studioSurface(theme)
            VStack(spacing:0) {
                VStack(alignment:.leading,spacing:6) {
                    HStack {
                        SectionTitle(name:"菜单栏图标",icon:"menubar.rectangle",tint:theme.cpu)
                        Spacer()
                        controlModes
                    }
                    Text(bar.shortcutWarning ?? controlHint)
                        .font(.system(size:12)).foregroundStyle(bar.shortcutWarning == nil ? theme.palette.muted : theme.warning)
                        .padding(.leading,26)
                }.padding(.top,4).padding(.bottom,12)
                Divider()
                HStack {
                    SectionTitle(name:"实时读数",icon:"waveform.path.ecg",tint:theme.cpu)
                    Spacer()
                    Picker("实时读数",selection:$metric) {
                        ForEach(MenuMetric.allCases) { option in Text(option.rawValue).tag(option) }
                    }.labelsHidden().frame(width:190)
                }.frame(height:46)
                Divider()
                HStack {
                    SectionTitle(name:"登录时启动麦伴",icon:"power",tint:theme.cpu)
                    Spacer()
                    if preview { Text("预览版不更改登录项").foregroundStyle(theme.palette.muted) }
                    Toggle("登录时启动麦伴",isOn:Binding(get:{model.login}, set:model.setLogin))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(preview)
                }.frame(height:46)
            }.padding(.horizontal,20).padding(.vertical,9).studioSurface(theme)
            HStack(spacing:14) {
                MaiEmblem(side:42,theme:theme)
                VStack(alignment:.leading,spacing:5) {
                    Text(Product.name + "   " + Product.version).font(.system(size:15,weight:.semibold))
                    Text("Mac 小助手").foregroundStyle(theme.palette.muted).font(.system(size:12))
                }
                Spacer()
                if let url = Bundle.main.url(forResource:"README",withExtension:"md") {
                    Button("使用与开源说明") { NSWorkspace.shared.open(url) }.foregroundStyle(theme.palette.accent)
                    Divider().frame(height:16)
                }
                Button("退出麦伴") { NSApp.terminate(nil) }.foregroundStyle(theme.palette.accent).keyboardShortcut("q")
            }.padding(.horizontal,20).padding(.vertical,15).studioSurface(theme)
            HStack {
                Image(systemName:"info.circle")
                Text("退出麦伴后，菜单栏图标会全部展开，电池限充后台继续运行。")
            }.foregroundStyle(theme.palette.muted).font(.system(size:12)).padding(.leading,3)
            if let error = model.error, error.hasPrefix("登录启动") {
                Text(error).foregroundStyle(theme.warning).lineLimit(2)
            }
        }.padding(.horizontal,24).frame(width:760)
    }

    private var controlHint: String {
        if bar.keyboardOnly { return "按 ⌃⌥M 唤出仪表盘，点齿轮可恢复图标。实时读数保持原位置。" }
        if !bar.active { return "点图标打开仪表盘。启用菜单栏管理后，即可展开和收起隐藏区。" }
        switch bar.controlMode {
        case .arrow: return "点箭头展开或收起隐藏区，按住 ⌥ 点按打开仪表盘。"
        case .both: return "点小猫打开仪表盘，右键点小猫或点箭头切换隐藏区。"
        default: return "点小猫打开仪表盘，右键展开或收起隐藏区。"
        }
    }

    private var controlModes: some View {
        HStack(spacing:0) {
            ForEach(MenuControlMode.allCases) { mode in
                let selected = mode == bar.controlMode
                Button { bar.setControlMode(mode) } label: {
                    HStack(spacing:5) {
                        HStack(spacing:1) {
                            if mode.showsHandle { Image(systemName:"chevron.left").font(.system(size:11,weight:.semibold)) }
                            if mode.showsBadge { Image(nsImage:MaiMark.statusImage).resizable().frame(width:17,height:17) }
                            if mode == .hidden { Image(systemName:"eye.slash") }
                        }.accessibilityHidden(true)
                        Text(mode.title)
                    }
                    .font(.system(size:12.5,weight:selected ? .semibold : .medium))
                    .foregroundStyle(selected ? theme.palette.accent : theme.palette.muted)
                    .frame(width:108,height:30).contentShape(Capsule())
                    .background {
                        if selected {
                            if theme == .liquid { LiquidSurface(kind:.selected,radius:15) }
                            else { Capsule().fill(theme.dark ? Color.white.opacity(0.12) : Color.white.opacity(0.92)) }
                        }
                    }
                }.accessibilityLabel(mode.title).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(3).background {
            if theme == .liquid { LiquidSurface(kind:.track,radius:18) }
            else { Capsule().fill(theme.palette.muted.opacity(0.11)) }
        }.disabled(bar.busy)
    }

    private func thumbnail(_ option: Theme) -> some View {
        let chosen = option == theme
        let dim = option.dark || (option == .liquid && scheme == .dark)
        return Button { model.theme = option } label: {
            VStack(spacing:11) {
                HStack(spacing:5) {
                    VStack(spacing:4) {
                        Circle().fill(option.palette.accent).frame(width:12,height:12)
                        ForEach(0..<3) { _ in Capsule().fill(option.palette.muted.opacity(0.33)).frame(width:16,height:3) }
                        Spacer()
                    }.padding(5).background(.white.opacity(dim ? 0.09 : 0.6),in:RoundedRectangle(cornerRadius:5))
                    VStack(spacing:5) {
                        HStack(spacing:5) {
                            ForEach(Resource.allCases) { resource in
                                Circle().trim(from:0,to:0.76).stroke(resource.tint(option),style:.init(lineWidth:3,lineCap:.round))
                                    .rotationEffect(.degrees(135)).padding(5).frame(maxWidth:.infinity)
                                    .background(.white.opacity(dim ? 0.09 : 0.85),in:RoundedRectangle(cornerRadius:5))
                            }
                        }
                        HStack(spacing:4) {
                            Image(systemName:"waveform.path.ecg").foregroundStyle(option.cpu).font(.system(size:19))
                            Capsule().fill(option.ram.opacity(0.45)).frame(height:4)
                        }.padding(6).background(.white.opacity(dim ? 0.09 : 0.85),in:RoundedRectangle(cornerRadius:5))
                    }
                }.padding(8).frame(maxWidth:.infinity).frame(height:90)
                    .background(StudioBackdrop(theme:option)).clipShape(RoundedRectangle(cornerRadius:12))
                    .overlay { RoundedRectangle(cornerRadius:12).strokeBorder(chosen ? theme.palette.accent : theme.palette.border,lineWidth:chosen ? 2 : 1) }
                HStack(spacing:5) {
                    Image(systemName:chosen ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(chosen ? theme.palette.accent : theme.palette.muted)
                    Text(option.title)
                }.font(.system(size:13,weight:chosen ? .semibold : .regular))
            }
        }.accessibilityLabel(option.title).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
