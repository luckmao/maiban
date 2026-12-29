import SwiftUI

struct Dashboard: View {
    @ObservedObject var model: ChargeModel
    @ObservedObject var monitor: DeviceMonitor
    @ObservedObject var bar: BarManager
    let open: (AssistantPage) -> Void
    private var theme: Theme { model.theme }
    private var colors: Theme.Palette { theme.palette }
    private var thermalTint: Color {
        guard let current = model.latest else { return colors.muted }
        return current.pressure == .nominal ? theme.good : theme.warning
    }

    var body: some View {
        VStack(spacing: 16) {
            heading
            Dials(theme: theme, sample: monitor.current)
                .frame(height: 191)
            HStack(spacing: 14) {
                ActivityChart(samples: monitor.samples, theme: theme)
                CoolingCard(model:model).frame(width:308)
            }.frame(height:205)
            ToolLinks(model:model,bar:bar,open:open)
        }.padding(.horizontal,24)
        .frame(width:760,height:622)
    }

    private var heading: some View {
        HStack(spacing: 12) {
            VStack(alignment:.leading, spacing: 5) {
                Text("仪表盘").font(.system(size:25,weight:.bold))
                Text("\(Product.chip)   ·   \(Product.cores) 核   ·   \(Product.system)")
                    .foregroundStyle(colors.muted).font(.system(size:13,weight:.medium))
            }
            Spacer()
            HStack(spacing:6) {
                Circle().fill(thermalTint).frame(width:7,height:7)
                Text(model.latest.map { "热状态" + $0.pressureLabel } ?? "读取热状态")
            }.foregroundStyle(thermalTint).font(.system(size:12,weight:.semibold))
                .help("由 macOS 报告的系统热状态")
            Rectangle().fill(colors.muted.opacity(0.22)).frame(width:1,height:13)
            if let date = monitor.current?.time {
                Text(date,format:.dateTime.hour(.twoDigits(amPM:.omitted)).minute().second())
                    .font(.system(size:12,design:theme.design)).monospacedDigit().foregroundStyle(colors.muted)
                    .help("最近一次系统采样")
            }
            Button {
                monitor.refresh()
                model.refresh()
                if bar.active && !bar.busy { bar.refresh() }
            } label: {
                Image(systemName:"arrow.clockwise").font(.system(size:14,weight:.semibold)).frame(width:32,height:32)
                    .background {
                        if theme == .liquid { LiquidSurface(kind:.control,radius:16) }
                        else { Circle().fill(theme.dark ? Color.white.opacity(0.1) : .white.opacity(0.63)) }
                    }
            }.accessibilityLabel("刷新仪表盘").help("立即刷新")
        }.frame(height:54)
    }
}

struct Dials: View {
    let theme: Theme
    let sample: MachineSample?
    var compact = false
    var body: some View {
        HStack(spacing:compact ? 8 : 14) {
            ForEach(Resource.allCases) { resource in
                VStack(spacing:compact ? 5 : 7) {
                    if !compact {
                        SectionTitle(name:resource.rawValue,icon:resource.icon,tint:resource.tint(theme))
                            .frame(maxWidth:.infinity,alignment:.leading).padding(.leading,18)
                    }
                    ResourceDial(resource:resource,sample:sample,theme:theme,compact:compact)
                    Text(compact ? resource.rawValue.replacingOccurrences(of:"使用率",with:"") : resource.caption(sample))
                        .font(.system(size:compact ? 12 : 12.5,weight:.medium,design:theme.design))
                        .monospacedDigit().foregroundStyle(theme.palette.muted)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    .studioSurface(theme).help(resource.help)
            }
        }
    }
}

struct CoolingCard: View {
    @ObservedObject var model: ChargeModel
    @State private var detail: SensorGroup?
    private var theme: Theme { model.theme }
    private var panel: ChargePanel { ChargePanel(model:model,kind:.window) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SectionTitle(name:"温度与散热",icon:"thermometer.medium",tint:theme.ram)
                Spacer()
                Text(interval).font(.system(size:11)).foregroundStyle(theme.palette.muted)
            }.frame(height:22).padding(.bottom, 6)
            ForEach([SensorGroup.cpu,.gpu,.battery]) { g in
                Button { detail = g } label: {
                    HStack(spacing:9) {
                        Image(systemName:g.symbol).frame(width:18).foregroundStyle(g.tint(theme))
                        Text(g.rawValue).font(.system(size:13,weight:.medium)).frame(width:34,alignment:.leading)
                        panel.sparkline(g,color:g.tint(theme)).frame(height:21).padding(.horizontal, 4)
                        panel.number(g,size:16).frame(width:66,alignment:.trailing)
                        Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold)).foregroundStyle(theme.palette.muted)
                    }.frame(height:33)
                }.help(panel.sensorHelp(g))
            }
            Rectangle().fill(theme.palette.border).frame(height:0.8).padding(.vertical, 10)
            fanRow
        }.padding(.horizontal, 18).frame(maxHeight:.infinity).studioSurface(theme)
            .popover(item:$detail) { TemperatureDetail(model:model,group:$0) }
    }

    private var interval: String {
        guard let start = model.history.samples.first, let end = model.latest else { return "正在读取" }
        let seconds = Int(end.time.timeIntervalSince(start.time).rounded())
        if seconds < 1 { return "实时" }
        if seconds < 60 { return "近 \(seconds) 秒" }
        return "近 \(Int((Double(seconds) / 60).rounded())) 分钟"
    }

    @ViewBuilder private var fanRow: some View {
        if let fans = model.latest?.fans, fans.count == 2 {
            HStack(spacing:9) {
                ForEach(0..<2,id:\.self) { index in
                    if index == 1 { Divider().frame(height:14) }
                    HStack(spacing:4) {
                        Image(systemName:"fanblades.fill").font(.system(size:14)).foregroundStyle(theme.palette.muted)
                        Text("风扇 \(index + 1)").font(.system(size:11.5,weight:.medium))
                        Spacer(minLength:0)
                        Text(fans[index].map(String.init) ?? "—")
                            .font(.system(size:15,weight:.semibold,design:theme.design)).monospacedDigit()
                            .layoutPriority(1)
                        Text("RPM").font(.system(size:10,weight:.medium)).foregroundStyle(theme.palette.muted)
                    }.frame(maxWidth:.infinity).lineLimit(1).minimumScaleFactor(0.82)
                        .accessibilityElement(children:.combine)
                }
            }.frame(height:24)
        } else {
            panel.fans
        }
    }
}

struct ToolLinks: View {
    @ObservedObject var model: ChargeModel
    @ObservedObject var bar: BarManager
    var compact = false
    let open: (AssistantPage) -> Void
    private var theme: Theme { model.theme }
    private var batteryLine: String {
        let percent = model.percent.map { "\($0)%" } ?? "—"
        guard let status = model.status else { return percent + (model.busy ? "  ·  正在读取" : "  ·  状态未知") }
        let cap = status.compatibility.chargingControl && status.configuration.enabled && !status.isFullOnce
            ? "  ·  上限 \(status.configuration.upperLimitPercent)%" : ""
        return percent + cap + (compact && !cap.isEmpty ? "" : "  ·  " + status.headline)
    }
    private var barLine: String {
        if bar.blocked { return "其他工具正在管理" }
        if !bar.enabled { return "尚未启用" }
        if !bar.ready { return "正在同步" }
        return "常显 \(bar.layout.visible.count)  ·  隐藏 \(bar.layout.hidden.count)" +
            (compact ? "" : bar.expanded ? "  ·  已展开" : "  ·  已收起")
    }

    var body: some View {
        HStack(spacing:compact ? 8 : 14) {
            card(.battery, detail:batteryLine, color:theme.good)
            card(.menu, detail:barLine, color:theme.cpu)
        }.frame(height:compact ? 70 : 80)
    }

    private func card(_ page: AssistantPage, detail: String, color: Color) -> some View {
        Button { open(page) } label: {
            HStack(spacing:compact ? 7 : 13) {
                Image(systemName:page.symbol).foregroundStyle(color)
                    .font(.system(size:compact ? 16 : 21,weight:.medium))
                    .frame(width:compact ? 24 : 43,height:compact ? 24 : 43)
                    .background(color.opacity(compact ? 0 : 0.10),in:RoundedRectangle(cornerRadius:13))
                VStack(alignment:.leading,spacing:5) {
                    Text(page.rawValue).font(.system(size:compact ? 13 : 15,weight:.semibold))
                    Text(detail).font(.system(size:compact ? 11 : 12.5,weight:.medium)).foregroundStyle(theme.palette.muted)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength:0)
                Image(systemName:"chevron.right").font(.system(size:compact ? 10 : 12,weight:.semibold))
                    .foregroundStyle(theme.palette.muted)
            }.padding(.horizontal,compact ? 11 : 17).frame(maxWidth:.infinity,maxHeight:.infinity)
                .studioSurface(theme)
        }.accessibilityElement(children:.combine)
    }
}
