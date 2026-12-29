import SwiftUI

extension ChargePanel {
    func percent(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 1.5) {
            Text(model.percent.map(String.init) ?? "—")
                .font(theme == .carbon ? .custom("DINAlternate-Bold", size: size + 5) :
                    .system(size: size, weight: weight, design: theme == .forest ? .default : .rounded))
                .kerning(-size * 0.014)
            Text("%").font(.system(size: size * 0.48, weight: weight, design: .rounded))
        }.fixedSize().accessibilityElement(children: .combine).help(stateHelp)
    }

    var source: some View {
        HStack(spacing: 5) {
            Image(systemName: status?.powerSource == "电池供电" ? "battery.75percent" : "powerplug.fill")
                .font(.system(size: 12))
            Text(sourceTitle)
        }.font(.system(size: 12, weight: .medium))
    }

    var controls: some View {
        VStack(spacing: theme == .carbon ? 10 : 12) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("充电上限").font(.system(size: 14, weight: .semibold))
                if theme != .pearl, let selectedLimit {
                    Text("\(selectedLimit)%")
                        .font(.system(size: 15, weight: .bold, design: theme.design)).foregroundStyle(accent)
                }
                Spacer()
                Text(status?.limitHint ?? "等待后台确认").font(.system(size: 12)).foregroundStyle(faint)
            }.help(stateHelp)
            limitOptions
            HStack(spacing: 9) {
                let once = status?.isFullOnce == true
                action(once ? "取消本次充满" : "本次充满 100%", once ? "xmark.circle" : "bolt.fill") {
                    model.perform(once ? .cancelFull : .fullOnce)
                }.help(once ? "立即恢复原上限" : "本次充到 100% 后自动恢复原上限")
                action("暂停限充", "pause.circle") {
                    model.perform(.pause)
                }.help("允许正常充满，重新选择上限后恢复限充")
            }.disabled(status?.configuration.enabled != true)
        }.disabled(!canControl || model.busy)
    }

    private var limitOptions: some View {
        let minimal = theme == .pearl
        let nature = theme == .forest
        let track = minimal ? Color(0xF0F2F5) : nature ? Color(0xE6EBE2) :
            theme == .glass ? Color.white.opacity(0.55) : .clear
        return HStack(spacing: theme.dark ? 4 : 1) {
            ForEach(status?.availableLimits ?? ChargeCommand.limits, id: \.self) { value in
                let on = selectedLimit == value
                Button { model.perform(.limit(value)) } label: {
                    Text("\(value)%")
                        .font(.system(size: theme.dark ? 12 : 13, weight: on ? .bold : .medium, design: theme.design))
                        .foregroundStyle(on ? (theme.dark ? Color(0x180D06) : Color.white) : ink)
                        .frame(maxWidth: .infinity).frame(height: nature ? 30 : 31)
                        .background {
                            if theme == .liquid {
                                if on { LiquidSurface(kind:.primary,radius:16) }
                            } else {
                                RoundedRectangle(cornerRadius: theme.dark ? 5 : minimal ? 8 : 16)
                                    .fill(on ? accent : (theme.dark ? Color(0x292B2F) : .clear))
                                    .shadow(color: on ? accent.opacity(0.13) : .clear, radius: 3, y: 1)
                            }
                        }
                }
                .accessibilityLabel("充电上限 \(value)%")
                .accessibilityAddTraits(on ? .isSelected : [])
                .help("设为 \(value)% 上限，取消本次充满")
            }
        }
        .padding(theme.dark ? 0 : 3)
        .background {
            if theme == .liquid { LiquidSurface(kind:.track,radius:19) }
            else { RoundedRectangle(cornerRadius:minimal ? 11 : 22).fill(track) }
        }
    }

    private func action(_ title: String, _ icon: String, _ handler: @escaping () -> Void) -> some View {
        let radius: CGFloat = theme.dark ? 5 : theme == .pearl ? 10 : 16
        return Button(action: handler) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .medium))
                Text(title).font(.system(size: 13, weight: .medium))
            }
            .frame(maxWidth: .infinity).frame(height: 33)
            .background {
                if theme == .liquid { LiquidSurface(kind:.control,radius:17) }
                else {
                    RoundedRectangle(cornerRadius:radius).fill(theme == .glass ? Color.white.opacity(0.28) : Color.clear)
                        .overlay(RoundedRectangle(cornerRadius:radius).strokeBorder(theme == .glass ? Color.white.opacity(0.9) : border))
                }
            }
        }
    }
}
