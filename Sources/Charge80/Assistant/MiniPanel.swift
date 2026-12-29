import SwiftUI

/// The tabs and the charge controls all occupy the same popover, including its arrow.
struct MiniPanel: View {
    @ObservedObject var model: ChargeModel
    @ObservedObject var monitor: DeviceMonitor
    @ObservedObject var bar: BarManager
    let showPanel: (AssistantPage) -> Void
    enum Tab: String, CaseIterable {
        case overview = "系统概览", tools = "常用功能"
    }
    @State var tab = Tab.tools
    @State var apps: [AppMemory]? = nil
    @State private var power = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection
    private var liquid: Bool { theme == .liquid }
    private var theme: Theme { model.theme }
    private var colors: Theme.Palette { theme.palette }
    private var surface: Color { theme == .glass ? Color(0xFBFCFF) : colors.background }
    private var separator: some View { Rectangle().fill(colors.ink.opacity(0.10)).frame(height:1) }
    private var sample: MachineSample? { monitor.current }

    var body: some View {
        Group {
            if power {
                ChargePanel(model:model,kind:.menu,goBack:{ power = false },
                            showWindow:{ showPanel(.battery) },showBarEditor:{ showPanel(.menu) })
            } else {
                VStack(spacing:0) {
                    if liquid { glassTabs } else { tabs }
                    if tab == .overview {
                        overview
                    } else {
                        tools
                    }
                    footer
                }
                .foregroundStyle(colors.ink).buttonStyle(PanelPress())
                .background { if liquid { LiquidBackdrop() } else { surface } }
            }
        }
        .frame(width:ChargePanel.size.width,height:ChargePanel.size.height)
        .tint(colors.accent)
        .themeScheme(theme)
    }

    private func refresh() {
        monitor.refresh()
        model.refresh()
        if bar.active && !bar.busy { bar.refresh() }
    }

    private var glassTabs: some View {
        HStack {
            HStack(spacing:0) {
                ForEach(Tab.allCases,id:\.self) { option in
                    let on = tab == option
                    Button { tab = option } label: {
                        Label(option.rawValue,systemImage:option == .overview ? "square.grid.2x2.fill" : "slider.horizontal.3")
                            .font(.system(size:13,weight:on ? .semibold : .medium))
                            .foregroundStyle(on ? colors.accent : colors.muted)
                            .frame(width:116,height:33)
                            .background {
                                if on {
                                    LiquidSurface(kind:.selected,radius:17)
                                        .matchedGeometryEffect(id:"tab",in:selection)
                                }
                            }
                    }.accessibilityAddTraits(on ? .isSelected : [])
                }
            }.padding(3).background { LiquidSurface(kind:.track,radius:20) }
                .animation(reduceMotion ? nil : .snappy(duration:0.24),value:tab)
                .simultaneousGesture(DragGesture(minimumDistance:12).onEnded { drag in
                    if abs(drag.translation.width) > abs(drag.translation.height) {
                        tab = drag.translation.width > 0 ? .tools : .overview
                    }
                })
            Spacer()
            Button(action:refresh) {
                Image(systemName:"arrow.clockwise").font(.system(size:15,weight:.medium))
                    .frame(width:37,height:37).background { LiquidSurface(kind:.control,radius:19) }
            }.disabled(model.busy).help("刷新读数").accessibilityLabel("刷新读数")
        }.padding(.horizontal,16).frame(height:60)
    }

    private var tabs: some View {
        HStack(spacing:27) {
            ForEach(Tab.allCases,id:\.self) { option in
                let selected = tab == option
                Button { tab = option } label: {
                    Text(option.rawValue).font(.system(size:14,weight:selected ? .semibold : .medium))
                        .foregroundStyle(selected ? colors.ink : colors.muted)
                        .frame(height:46)
                        .overlay(alignment:.bottom) {
                            Capsule().fill(selected ? colors.accent : Color.clear).frame(height:2.5)
                        }
                }.accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
            Button(action:refresh) {
                Image(systemName:"arrow.clockwise").font(.system(size:14,weight:.medium))
                    .foregroundStyle(colors.muted).frame(width:28,height:30)
            }.disabled(model.busy).help("刷新读数").accessibilityLabel("刷新读数")
        }.padding(.leading,21).padding(.trailing,13)
            .background(alignment:.bottom) { separator }
    }

    private var overview: some View {
        VStack(spacing:0) {
            battery
            HStack(spacing:0) {
                resource("cpu","CPU",sample?.cpu.map { "\(Int(($0.total*100).rounded()))%" } ?? "—",theme.cpu)
                Divider().frame(height:18)
                resource("arrow.up","上传",NetworkRate.text(sample?.network?.up),theme.ram)
                Divider().frame(height:18)
                resource("arrow.down","下载",NetworkRate.text(sample?.network?.down),theme.disk)
            }.padding(.horizontal,liquid ? 7 : 14).frame(height:liquid ? 42 : 46)
                .background {
                    if liquid { LiquidSurface(radius:18) }
                    else { colors.accent.opacity(theme.dark ? 0.065 : 0.04) }
                }
                .overlay(alignment:.top) { if !liquid { separator } }
                .overlay(alignment:.bottom) { if !liquid { separator } }
                .padding(.horizontal,liquid ? 15 : 0)
            memoryTitle
            memoryList.frame(height:liquid ? 272 : 288)
        }
        .task {
            while !Task.isCancelled {
                let latest = await AppMemory.snapshot()
                guard !Task.isCancelled else { return }
                apps = latest
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }

    private var battery: some View {
        let status = model.status
        let powerIcon = status?.battery.state == "charging" ? "bolt.fill" :
            (status?.charging.pluggedIn == true ? "powerplug.fill" : "battery.75percent")
        let level = model.percent.map { "\($0)%" } ?? "—"
        let info = status.map { s in
            if s.compatibility.chargingControl, s.configuration.enabled, !s.isFullOnce {
                return s.powerSource + " · 上限 \(s.configuration.upperLimitPercent)%"
            }
            return s.headline
        } ?? (model.busy ? "正在读取电池" : "未获取限充状态")
        let color = theme == .glass ? theme.cpu : colors.accent
        return HStack(spacing:15) {
            if liquid {
                LiquidGauge(percent:model.percent,icon:powerIcon)
            } else {
                ZStack {
                    Circle().stroke(color.opacity(0.12),lineWidth:5)
                    Circle().trim(from:0,to:CGFloat(min(100,max(0,model.percent ?? 0)))/100)
                        .stroke(AngularGradient(colors:[color.opacity(0.45),color],center:.center),
                                style:StrokeStyle(lineWidth:5,lineCap:.round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName:powerIcon)
                        .font(.system(size:23,weight:.medium)).foregroundStyle(color)
                }.frame(width:54,height:54).padding(.horizontal,3).accessibilityHidden(true)
            }
            VStack(alignment:.leading,spacing:2) {
                Text(level).font(.system(size:29,weight:.semibold,design:theme.design)).monospacedDigit()
                Text(info).foregroundStyle(colors.muted).font(.system(size:12))
            }.lineLimit(1).minimumScaleFactor(0.86).accessibilityElement(children:.combine)
            Spacer(minLength:0)
            Button { power = true } label: {
                Text("电池管理").font(.system(size:13,weight:.medium))
                    .foregroundStyle(theme.foregroundOnTint)
                    .padding(.horizontal,liquid ? 17 : 14).frame(height:liquid ? 35 : 30)
                    .background {
                        if liquid { LiquidSurface(kind:.primary,radius:18) }
                        else { RoundedRectangle(cornerRadius:7).fill(colors.accent) }
                    }
            }.help("在这里调节充电上限")
        }.padding(.horizontal,liquid ? 18 : 21).frame(height:liquid ? 90 : 96)
    }

    private func resource(_ icon:String, _ name:String, _ value:String, _ tint:Color) -> some View {
        HStack(spacing:5) {
            Image(systemName:icon).foregroundStyle(tint).font(.system(size:13,weight:.semibold))
            if name == "CPU" { Text(name).foregroundStyle(colors.muted) }
            Text(value).monospacedDigit()
        }.font(.system(size:12.5,weight:.medium)).lineLimit(1).minimumScaleFactor(0.78)
            .frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
            .accessibilityLabel(name + " " + value).help(name + " " + value)
    }

    private var memoryTitle: some View {
        let percent = sample?.ram.map { "\(Int(($0.fraction*100).rounded()))%" } ?? "—"
        return HStack(spacing:7) {
            Image(systemName:"memorychip").font(.system(size:15))
            Text("内存占用")
            Text(percent).monospacedDigit().foregroundStyle(theme.ram)
            Spacer()
            Text(Resource.memory.caption(sample)).monospacedDigit()
                .font(.system(size:12)).foregroundStyle(colors.muted)
        }.font(.system(size:13.5,weight:.semibold)).frame(height:liquid ? 44 : 46).padding(.horizontal,20)
            .help(Resource.memory.help)
    }

    @ViewBuilder private var memoryList: some View {
        if let apps, let highest = apps.first?.bytes, highest > 0 {
            ScrollView(.vertical) {
                VStack(spacing:0) {
                    ForEach(apps) { app in
                        HStack(spacing:9) {
                            Group {
                                if let icon = app.icon {
                                    Image(nsImage:icon).resizable().interpolation(.high)
                                } else { Image(systemName:"app") }
                            }.frame(width:20,height:20).accessibilityHidden(true)
                            Text(app.name).font(.system(size:13)).lineLimit(1).truncationMode(.tail)
                            Spacer(minLength:3)
                            Text(AppMemory.formatted(app.bytes)).monospacedDigit()
                                .frame(width:79,alignment:.trailing)
                        }.padding(.horizontal,7).frame(height:29)
                            .background(alignment:.leading) {
                                GeometryReader { proxy in
                                    RoundedRectangle(cornerRadius:liquid ? 10 : 5)
                                        .fill(liquid ? colors.accent.opacity(0.088) : colors.ink.opacity(theme.dark ? 0.095 : 0.062))
                                        .frame(width:max(2,(proxy.size.width-95)*CGFloat(app.bytes)/CGFloat(highest)))
                                }
                            }.frame(height:liquid ? 34 : 36).accessibilityElement(children:.combine)
                            .help("\(app.name) · 已合并应用包内 \(app.processes) 个可读进程的内存占用")
                    }
                }.padding(.horizontal,liquid ? 16 : 14)
            }.scrollBounceBehavior(.basedOnSize).font(.system(size:13))
        } else {
            Text(apps == nil ? "正在读取应用内存…" : "暂无可读取的应用")
                .foregroundStyle(colors.muted).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }

    private var tools: some View {
        VStack(spacing:13) {
            Dials(theme:theme,sample:sample,compact:true).frame(height:119)
            CoolingCard(model:model).frame(height:201)
            ToolLinks(model:model,bar:bar,compact:true) { page in
                if page == .battery { power = true } else { showPanel(page) }
            }
            HStack(spacing:6) {
                Image(systemName:"internaldrive")
                Text("磁盘" + Resource.disk.caption(sample))
                Spacer()
                Text(Product.chip)
            }.foregroundStyle(colors.muted).font(.system(size:11.5)).lineLimit(1)
        }.padding(.horizontal,16).frame(maxWidth:.infinity,maxHeight:.infinity)
            .background { if !liquid { StudioBackdrop(theme:theme) } }
    }

    private var footer: some View {
        HStack {
            Button { showPanel(.settings) } label: {
                Image(systemName:"gearshape").frame(width:liquid ? 38 : 30,height:liquid ? 38 : 30)
                    .background { if liquid { LiquidSurface(kind:.control,radius:19) } }
            }.accessibilityLabel("设置").help("设置")
            Spacer()
            Button { showPanel(.home) } label: {
                HStack(spacing:6) {
                    Text("打开麦伴").font(.system(size:13,weight:.medium))
                    Image(systemName:"arrow.up.right").font(.system(size:10,weight:.semibold))
                }.padding(.horizontal,19).frame(height:liquid ? 38 : 28)
                    .background {
                        if liquid { LiquidSurface(kind:.control,radius:19) }
                        else {
                            RoundedRectangle(cornerRadius:6).fill(surface)
                                .overlay { RoundedRectangle(cornerRadius:6).strokeBorder(colors.ink.opacity(0.09)) }
                        }
                    }
            }.accessibilityLabel("打开麦伴").help("打开完整仪表盘")
            Spacer()
            if bar.keyboardOnly && bar.active {
                let label = bar.expanded ? "收起隐藏区" : "展开隐藏区"
                Button(action:bar.toggle) {
                    Image(systemName:bar.expanded ? "chevron.right" : "chevron.left")
                        .frame(width:liquid ? 38 : 30,height:liquid ? 38 : 30)
                        .background { if liquid { LiquidSurface(kind:.control,radius:19) } }
                }.accessibilityLabel(label).help(label).disabled(bar.busy)
            }
            Button { showPanel(.menu) } label: {
                Image(systemName:"menubar.rectangle").frame(width:liquid ? 38 : 30,height:liquid ? 38 : 30)
                    .background { if liquid { LiquidSurface(kind:.control,radius:19) } }
            }.accessibilityLabel("菜单栏管理").help("菜单栏管理")
        }.font(.system(size:16)).foregroundStyle(liquid ? colors.ink : colors.muted)
            .padding(.horizontal,liquid ? 16 : 12).frame(height:liquid ? 60 : 46)
            .background { if !liquid { colors.ink.opacity(0.035) } }
            .overlay(alignment:.top) { if !liquid { separator } }
    }
}
