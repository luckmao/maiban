import SwiftUI

private enum Statistic: String, CaseIterable, Identifiable {
    case network = "网络", cpu = "CPU", ram = "内存"
    var id: Self { self }
    var label: String {
        switch self { case .network: return "网络速率"; case .cpu: return "处理器负载"; case .ram: return "内存用量" }
    }
    var symbol: String {
        switch self { case .network: return "network"; case .cpu: return "cpu"; case .ram: return "memorychip" }
    }
    func name(_ first: Bool) -> String {
        switch self { case .network: return first ? "下载" : "上传"; case .cpu: return first ? "用户" : "系统"; case .ram: return first ? "已用" : "可用" }
    }
    func value(_ sample: MachineSample?, first: Bool) -> Double? {
        switch self {
        case .network: return first ? sample?.network?.down : sample?.network?.up
        case .cpu: return first ? sample?.cpu?.user : sample?.cpu?.system
        case .ram: return first ? sample?.ram?.used : sample?.ram?.free
        }
    }
    func text(_ v: Double?) -> String {
        guard let v else { return "—" }
        switch self {
        case .network: return NetworkRate.text(v)
        case .cpu: return String(format:"%.1f%%", v * 100)
        case .ram: return String(format:"%.1f GB", v / 1073741824)
        }
    }
}

struct ActivityChart: View {
    private struct Drawing: Equatable {
        let metric: Statistic
        let theme: Theme
        let first: Date?
        let last: Date?
        let cursor: Date?
    }

    let samples: [MachineSample]
    let theme: Theme
    @State private var metric = Statistic.network
    @State private var point: CGFloat?
    private var firstColor: Color { theme.cpu }
    private var secondColor: Color { theme.disk }
    private var end: Date { samples.last?.time ?? .now }
    private var duration: TimeInterval {
        let actual = end.timeIntervalSince(samples.first?.time ?? end)
        return max(5, min(300, actual))
    }
    private var reading: MachineSample? {
        guard let point else { return samples.last }
        let date = end.addingTimeInterval(-duration * (1 - Double(point)))
        return samples.min { abs($0.time.timeIntervalSince(date)) < abs($1.time.timeIntervalSince(date)) }
    }
    private var spanText: String {
        duration >= 299 ? "近 5 分钟" : "近 \(Int(duration.rounded())) 秒"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SectionTitle(name: metric.label, icon: metric.symbol, tint: theme.cpu)
                Spacer()
                Picker("趋势指标", selection: $metric) {
                    ForEach(Statistic.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(width: 150)
            }.frame(height: 23)
            HStack(spacing: 12) {
                value(true)
                value(false)
            }.padding(.vertical, 12)
            GeometryReader { geometry in
                // The history is append-only. Moving inside a sample's time bin
                // changes no pixels until the nearest reading changes.
                PlotCanvas(Drawing(metric: metric, theme: theme, first: samples.first?.time,
                                   last: samples.last?.time, cursor: point == nil ? nil : reading?.time),
                           paint: draw)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location): point = min(1,max(0,(location.x - 4) / max(1,geometry.size.width - 8)))
                    case .ended: point = nil
                    }
                }
            }
            HStack {
                Text(spanText)
                Spacer()
                if let reading, point != nil {
                    Text(reading.time, format: .dateTime.hour(.twoDigits(amPM:.omitted)).minute().second()).monospacedDigit()
                } else { Text("现在") }
            }.font(.system(size: 11)).foregroundStyle(theme.palette.muted).padding(.top, 8)
        }
        .padding(.horizontal, 19).padding(.vertical, 16)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .studioSurface(theme)
        .help("移到曲线上查看采样值。网络速率汇总当前活跃的 en 网络接口。")
    }

    private func value(_ first: Bool) -> some View {
        let color = first ? firstColor : secondColor
        return HStack(spacing: 5) {
            if metric == .network {
                Image(systemName: first ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                    .font(.system(size: 15)).foregroundStyle(color)
            } else {
                Circle().fill(color).frame(width:8,height:8)
            }
            Text(metric.name(first)).font(.system(size: 12)).foregroundStyle(theme.palette.muted)
            Text(metric.text(metric.value(reading, first:first)))
                .font(.system(size: 17,weight:.semibold,design:theme.design)).monospacedDigit()
        }.frame(maxWidth:.infinity,alignment:.leading).lineLimit(1).minimumScaleFactor(0.8)
    }

    private func draw(_ context: PlotContext, _ size: CGSize) {
        let w = size.width - 8, h = size.height - 8, stop = end, span = duration
        context.cg.translateBy(x:4,y:4)
        guard w > 0 && h > 0 else { return }
        func x(_ date: Date) -> CGFloat { w * CGFloat(1 + date.timeIntervalSince(stop)/span) }
        let grid = theme.palette.muted.opacity(0.21)
        for i in 0...3 {
            let y = h * CGFloat(i) / 3
            var line = Path()
            line.move(to: CGPoint(x:0,y:y))
            line.addLine(to: CGPoint(x:w,y:y))
            context.stroke(line, with: .color(grid), style: .init(lineWidth: 0.8,dash: i == 3 ? [] : [3,4]))
        }
        var ceiling = 0.0
        for s in samples {
            ceiling = max(ceiling, metric.value(s, first:true) ?? 0, metric.value(s, first:false) ?? 0)
        }
        if metric == .ram { ceiling = samples.last?.ram?.total ?? ceiling }
        if ceiling <= 0 { ceiling = 1 }
        let highlight = reading?.time
        if point != nil, let highlight {
            let x = x(highlight)
            var cursor = Path()
            cursor.move(to: CGPoint(x:x,y:0))
            cursor.addLine(to: CGPoint(x:x,y:h))
            context.stroke(cursor,with:.color(theme.palette.muted.opacity(0.6)),style:.init(lineWidth:1,dash:[3,2]))
        }
        for first in [true, false] {
            let color = first ? firstColor : secondColor
            var previous: Date?
            var segment = [CGPoint]()
            var marker: CGPoint?
            func paint(_ ctx: PlotContext) {
                guard let a = segment.first, let b = segment.last else { return }
                var stroke = Path()
                stroke.move(to:a)
                for p in segment.dropFirst() { stroke.addLine(to:p) }
                var area = stroke
                area.addLine(to: .init(x:b.x,y:h))
                area.addLine(to: .init(x:a.x,y:h))
                area.closeSubpath()
                let gradient = Gradient(colors: [color.opacity(0.25), color.opacity(0.01)])
                ctx.fill(area, with: .linearGradient(gradient,startPoint:.zero,endPoint:.init(x:0,y:h)))
                ctx.stroke(stroke,with:.color(color),style:.init(lineWidth:2,lineCap:.round,lineJoin:.round))
                segment.removeAll(keepingCapacity:true)
            }
            for s in samples {
                if let previous, s.time.timeIntervalSince(previous) > 6 { paint(context) }
                previous = s.time
                guard let v = metric.value(s,first:first) else { paint(context); continue }
                let pos = CGPoint(x:x(s.time),y:h * CGFloat(1 - v / ceiling * 0.92))
                segment.append(pos)
                if s.time == highlight { marker = pos }
            }
            paint(context)
            if let p = marker {
                let dot = Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6))
                context.fill(dot, with:.color(color))
                context.stroke(dot, with:.color(.white),lineWidth:1)
            }
        }
    }
}
