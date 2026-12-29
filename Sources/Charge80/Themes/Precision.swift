import SwiftUI

extension ChargePanel {
    var pearl: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            HStack(spacing: 24) {
                let value = fraction
                ZStack {
                    Circle().stroke(Color(0xE9F0ED), lineWidth: 10)
                    Circle().trim(from: 0, to: value)
                        .stroke(AngularGradient(colors: [Color(0x1BBA89), Color(0x69DBA0), Color(0x09AB75), Color(0x009D68)],
                                                center: .center), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if let markerLimit {
                        Circle().fill(ink).frame(width: 5, height: 5).overlay(Circle().stroke(.white, lineWidth: 1.4))
                            .offset(y: -52).rotationEffect(.degrees(Double(markerLimit)*3.6))
                    }
                    percent(model.percent == 100 ? 32 : 40)
                }.frame(width: 104, height: 104).padding(6).fixedSize()
                VStack(alignment: .leading, spacing: 8) {
                    source.foregroundStyle(faint)
                    Text(headline).font(.system(size: 22, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.70)
                    HStack(spacing: 5) {
                        Image(systemName: stateIcon)
                        Text(canControl ? (markerLimit.map { "上限 \($0)%" } ?? "允许充至 100%") : "仅监测")
                    }.font(.system(size: 12, weight: .semibold)).foregroundStyle(stateTint)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(stateTint.opacity(0.09), in: Capsule()).help(stateHelp)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, 8)
            Spacer(minLength: 14)
            controls
            Spacer(minLength: 12)
            hairline
            Spacer(minLength: 12)
            thermalTitle
            Spacer(minLength: 5)
            ForEach(SensorGroup.allCases) { metric in
                let color = metric.tint(theme)
                Button { detail = metric } label: {
                    HStack(spacing: 10) {
                        Image(systemName: metric.symbol)
                            .font(.system(size: 15, weight:.semibold)).foregroundStyle(color)
                            .frame(width: 30, height: 30).background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                        Text(metric.rawValue).font(.system(size: 14, weight: .medium)).frame(width: 46, alignment: .leading)
                        sparkline(metric, color: color).frame(height: 28)
                        number(metric, size: 20).frame(width: 83,alignment: .trailing)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight:.medium)).foregroundStyle(Color(0x969DA7))
                    }
                    .frame(height: 43)
                }.help("查看" + metric.rawValue + "温度趋势")
            }
            Spacer(minLength: 10)
            hairline
            Spacer(minLength: 10)
            fans
        }
        .padding(.horizontal, 22).padding(.vertical, 19)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.white)
    }

    var carbon: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 3)
            HStack(alignment: .center) {
                percent(68,.bold)
                Spacer()
                VStack(alignment: .trailing,spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: status?.charging.allowCharging == false && canControl ? "pause.fill" : stateIcon).font(.system(size: 12, weight: .bold))
                        Text(headline).font(.system(size: 16,weight: .semibold))
                    }.foregroundStyle(stateTint).lineLimit(1).minimumScaleFactor(0.8).help(stateHelp)
                    source.foregroundStyle(faint)
                }
            }.frame(height: 78)
            GeometryReader { geo in
                let count = 48
                HStack(spacing: 2.7) {
                    ForEach(0..<48) { i in
                        let active = Double(i) < Double(count) * fraction
                        RoundedRectangle(cornerRadius: 1.2)
                            .fill(active ? Color(red: 1, green: 0.39 + Double(i)/200, blue: 0.16) : Color(0x37393C))
                    }
                }
                if let markerLimit {
                    Path { p in
                        let x = geo.size.width * CGFloat(markerLimit)/100
                        p.move(to: .init(x: x-3.5, y: -8))
                        p.addLine(to: .init(x: x+3.5, y: -8))
                        p.addLine(to: .init(x: x, y: -3))
                        p.closeSubpath()
                    }.fill(ink)
                }
            }.frame(height: 20)
            Spacer(minLength: 14)
            controls
            Spacer(minLength: 14)
            hairline
            Spacer(minLength: 10)
            thermalTitle
            Spacer(minLength: 10)
            HStack(spacing: 9) {
                ForEach(SensorGroup.allCases) { sensor in
                    let selected = sensor == metric
                    Button { metric = sensor } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: sensor.symbol)
                                Text(sensor.rawValue)
                            }.font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(selected ? accent : faint)
                            number(sensor, size: 21)
                        }
                        .padding(.leading, 11).frame(maxWidth: .infinity, alignment: .leading).frame(height: 61)
                        .background(selected ? Color(0x35251F) : Color(0x242529), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? accent.opacity(0.9) : Color.clear))
                    }.accessibilityAddTraits(selected ? .isSelected : []).help(sensorHelp(sensor))
                }
            }
            Spacer(minLength: 11)
            selectedTrend
            Spacer(minLength: 12)
            hairline
            Spacer(minLength: 10)
            fans
        }.padding(.horizontal, 20).padding(.vertical, 18)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(LinearGradient(colors:[Color(0x202125), Color(0x17181B), Color(0x191A1D)],
                                   startPoint:.top, endPoint:.bottom))
    }
}
