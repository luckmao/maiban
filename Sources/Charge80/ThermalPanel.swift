import SwiftUI

extension ChargePanel {
    private var pressureColor: Color {
        switch model.latest?.pressure {
        case .nominal: return theme.dark ? Color(0x95D99A) : accent
        case .fair: return theme.warning
        case .serious, .critical: return theme == .liquid ? .adaptive(0xAC201D,0xFF9D97) : theme.dark ? Color(0xFF9188) : Color(0xAB2821)
        default: return faint
        }
    }

    var thermalTitle: some View {
        HStack(spacing: 5) {
            Text("温度与散热").font(.system(size: 15, weight: .semibold))
            Spacer()
            if let sample = model.latest {
                HStack(spacing: 6) {
                    Circle().fill(pressureColor).frame(width: 6, height: 6)
                    Text("热状态" + sample.pressureLabel)
                }.font(.system(size: 12, weight: .medium)).foregroundStyle(pressureColor)
                    .help("由 macOS 报告，与单个温度测点的读数相互独立")
            }
        }
    }

    @ViewBuilder var fans: some View {
        if let values = model.latest?.fans, !values.isEmpty {
            HStack(spacing: 15) {
                fan(1, values[0])
                if values.count > 1 {
                    Rectangle().fill(theme == .glass ? Color.white.opacity(0.9) : border).frame(width: 1, height: 15)
                    fan(2, values[1])
                }
                if values.count > 2 {
                    Menu("+\(values.count - 2)") {
                        ForEach(2..<values.count, id: \.self) { index in
                            Text("风扇 \(index + 1)  " + (values[index].map { "\($0) RPM" } ?? "暂不可用"))
                        }
                    }.fixedSize()
                }
            }.frame(height: 24)
        } else {
            Label(model.latest == nil ? "正在读取风扇" : model.latest?.fans == nil ? "风扇读数暂不可用" : "此设备没有风扇",
                  systemImage: "fanblades").foregroundStyle(faint).frame(height: 24)
        }
    }

    private func fan(_ index: Int, _ speed: Int?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "fanblades.fill").font(.system(size: 15, weight: .medium))
                .foregroundStyle(theme == .forest ? accent : faint)
            Text("风扇 \(index)").font(.system(size: 12, weight: .medium))
            Spacer(minLength: 3)
            Text(speed.map(String.init) ?? "—").font(.system(size: 16, weight: .semibold, design: theme.design))
            Text("RPM").font(.system(size: 11, weight: .medium, design: theme.design)).foregroundStyle(faint)
        }
        .lineLimit(1).minimumScaleFactor(0.80)
        .accessibilityElement(children: .combine)
        .help(speed.map { $0 == 0 ? "风扇当前停转" : "实测转速 \($0) 转/分钟" } ?? "无法读取此风扇转速")
    }

    func number(_ group: SensorGroup, size: CGFloat) -> some View {
        let reading = model.latest?.temperatures[group]
        return HStack(alignment: .firstTextBaseline, spacing: 1.5) {
            Text(reading.map { String(format: "%.1f", $0.average) } ?? "—")
                .font(.system(size: size, weight: .semibold, design: theme.design)).monospacedDigit()
            Text("°C").font(.system(size: size * 0.52, weight: .medium, design: theme.design))
        }.lineLimit(1).minimumScaleFactor(0.8)
    }

    func sensorHelp(_ sensor: SensorGroup) -> String {
        model.latest?.temperatures[sensor].map { "\($0.count) 个测点的均值，点击查看趋势" } ?? "读数暂不可用"
    }

    func sparkline(_ group: SensorGroup, color: Color) -> some View {
        Trace(history: model.history, group: group, color: color, grid: false, highlight: nil)
            .accessibilityHidden(true)
    }

    var selectedTrend: some View {
        TemperatureTrend(history: model.history, group: metric, theme: theme, expanded: false)
            .id(metric)
    }
}

struct TemperatureDetail: View {
    @ObservedObject var model: ChargeModel
    let group: SensorGroup
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(group.rawValue + " 温度").font(.title3.bold())
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            TemperatureTrend(history: model.history, group: group, theme: model.theme, expanded: true)
            if let current = model.latest?.temperatures[group] {
                Text(String(format: "当前均温 %.1f°C  ·  %d 个测点", current.average, current.count))
                    .font(.callout).foregroundStyle(model.theme.palette.muted)
            }
        }.padding(20).frame(width: 344)
            .foregroundStyle(model.theme.palette.ink)
            .background { if model.theme == .liquid { LiquidBackdrop() } else { model.theme.palette.background } }
            .themeScheme(model.theme)
    }
}

private struct TemperatureTrend: View {
    let history: ThermalHistory
    let group: SensorGroup
    let theme: Theme
    let expanded: Bool
    @State private var hover: Date?
    @State private var pinned: Date?
    private var tint: Color { expanded ? group.tint(theme) : theme.palette.accent }
    private var plotHeight: CGFloat { expanded ? 110 : theme.dark ? 66 : 43 }

    var body: some View {
        let points = history.points(for: group)
        let latest = history.samples.last
        let reading = latest?.temperatures[group]
        let start = points.first?.time ?? .distantPast
        let end = latest?.time ?? start
        let span = end.timeIntervalSince(start)
        let hasCurve = points.count > 1 && span > 0
        let focus = (pinned ?? hover).flatMap { time -> ThermalHistory.Point? in
            guard time >= start, time <= end else { return nil }
            return points.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
        }
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                if let focus {
                    Text(focus.time, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
                    Text(String(format: "%.1f°C", focus.value)).bold().foregroundStyle(tint)
                } else {
                    Text(group.rawValue + " 均温" + (hasCurve ? " · " + interval(span) : ""))
                }
                Spacer(minLength: 0)
                if let reading {
                    Text(String(format: "当前最高 %.1f°C", reading.hottest))
                        .foregroundStyle(theme.dark ? tint : theme.palette.muted)
                } else {
                    Text(latest == nil ? "正在读取" : "读数暂不可用")
                }
            }.font(.system(size: 11.5, weight: .medium, design: theme.dark ? .monospaced : .default))
                .monospacedDigit().foregroundStyle(theme.palette.muted)
            if hasCurve {
                GeometryReader { proxy in
                    let width = max(1, proxy.size.width - 8)
                    let dateAt = { (point: CGPoint) in
                        start.addingTimeInterval(span * min(1, max(0, (point.x - 4) / width)))
                    }
                    Trace(history: history, group: group, color: tint, grid: theme.dark, highlight: focus)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location): hover = dateAt(location)
                            case .ended: hover = nil
                            }
                        }
                        .onTapGesture { location in
                            pinned = (pinned ?? .distantPast) >= start ? nil : dateAt(location)
                        }
                        .help("移入查看历史读数，单击固定，再点取消")
                }
                .frame(height: plotHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(group.rawValue + " 平均温度走势")
                .accessibilityValue(String(format: "最低 %.1f，最高 %.1f 摄氏度",
                                           points.map(\.value).min() ?? 0, points.map(\.value).max() ?? 0))
            } else {
                Label(reading == nil && latest != nil ? "尚无可用的温度数据" : "等待下一次采样",
                      systemImage: "chart.xyaxis.line")
                    .font(.system(size: 12)).foregroundStyle(theme.palette.muted)
                    .frame(maxWidth: .infinity, minHeight: plotHeight)
            }
        }
    }

    private func interval(_ span: TimeInterval) -> String {
        span < 60 ? "近 \(Int(span.rounded())) 秒" : "近 \(Int((span / 60).rounded())) 分钟"
    }
}

/// Uses elapsed time, so changing the poll interval doesn't stretch the chart.
/// Each continuous run gets its own path, including after sleep or sensor loss.
private struct Trace: View {
    private struct Drawing: Equatable {
        let points: [ThermalHistory.Point]
        let end: Date?
        let color: Color.Resolved
        let grid: Bool
        let highlight: ThermalHistory.Point?
    }
    @Environment(\.colorScheme) private var scheme
    let history: ThermalHistory
    let group: SensorGroup
    let color: Color
    let grid: Bool
    let highlight: ThermalHistory.Point?

    var body: some View {
        let points = history.points(for: group)
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let input = Drawing(points: points, end: history.samples.last?.time, color: color.resolve(in: environment),
                            grid: grid, highlight: highlight)
        return PlotCanvas(input) { context, size in
            guard let start = points.first?.time, let end = input.end,
                  let low = points.map(\.value).min(), let high = points.map(\.value).max() else { return }
            let span = max(0.01, end.timeIntervalSince(start))
            let middle = (low + high) / 2
            let range = max(high - low, 0.75)
            let x = { (time: Date) in 4 + max(1, size.width - 8) * time.timeIntervalSince(start) / span }
            let y = { (value: Double) in size.height / 2 - (value - middle) / range * max(1, size.height - 9) }
            if grid {
                for n in 0...4 {
                    let offset = 1 + (size.height - 2) * Double(n) / 4
                    var line = Path()
                    line.move(to: .init(x: 0, y: offset))
                    line.addLine(to: .init(x: size.width, y: offset))
                    context.stroke(line, with: .color(.white.opacity(0.14)),
                                   style: .init(lineWidth: 0.7, dash: [2, 3]))
                }
                for n in 0...16 {
                    let offset = size.width * Double(n) / 16
                    var line = Path()
                    line.move(to: .init(x: offset, y: 0))
                    line.addLine(to: .init(x: offset, y: size.height))
                    context.stroke(line, with: .color(.white.opacity(0.075)), lineWidth: 0.6)
                }
            }
            let compact = size.height < 40
            for segment in Dictionary(grouping: points, by: \.segment).values {
                guard let first = segment.first, let last = segment.last else { continue }
                var curve = Path()
                var previous = CGPoint(x: x(first.time), y: y(first.value))
                curve.move(to: previous)
                for point in segment.dropFirst() {
                    let next = CGPoint(x: x(point.time), y: y(point.value))
                    let center = (previous.x + next.x) / 2
                    curve.addCurve(to: next, control1: .init(x: center, y: previous.y),
                                   control2: .init(x: center, y: next.y))
                    previous = next
                }
                var shade = curve
                shade.addLine(to: .init(x: previous.x, y: size.height))
                shade.addLine(to: .init(x: x(first.time), y: size.height))
                shade.closeSubpath()
                let gradient = Gradient(colors: [color.opacity(grid ? 0.32 : 0.18), color.opacity(0.01)])
                context.fill(shade, with: .linearGradient(gradient, startPoint: .zero, endPoint: .init(x: 0, y: size.height)))
                context.stroke(curve, with: .color(color),
                               style: .init(lineWidth: compact ? 1.45 : 1.9, lineCap: .round, lineJoin: .round))
                if segment.count == 1 || last.time == end {
                    let r = compact ? 2.2 : 3.2
                    context.fill(Path(ellipseIn: CGRect(x: previous.x - r, y: previous.y - r, width: 2*r, height: 2*r)),
                                 with: .color(color))
                }
            }
            if let highlight {
                let px = x(highlight.time), py = y(highlight.value)
                context.fill(Path(CGRect(x: px, y: 0, width: 1, height: size.height)), with: .color(color.opacity(0.55)))
                let dot = Path(ellipseIn: CGRect(x: px - 4, y: py - 4, width: 8, height: 8))
                context.fill(dot, with: .color(color))
                context.stroke(dot, with: .color(.white), lineWidth: 1.5)
            }
        }
    }
}
