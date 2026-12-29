import AppKit

/// Only these two controls are optional. The numeric meter has its own
/// status item and users can keep it on either side of the divider.
enum MenuControlMode: String, CaseIterable, Identifiable {
    case cat, arrow, both, hidden
    static let key = "menuControlMode"
    var id: Self { self }
    var showsBadge: Bool { self == .cat || self == .both }
    var showsHandle: Bool { self == .arrow || self == .both }
    var title: String {
        switch self {
        case .cat: return "只显示小猫"
        case .arrow: return "只显示箭头"
        case .both: return "全部显示"
        case .hidden: return "全部隐藏"
        }
    }

    static func saved(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .cat
    }
}

/// Window IDs are used only during the current login session. AppKit saves actual
/// status item positions. No copies of other apps' icons or layouts are persisted.
struct BarItem: Identifiable, Equatable {
    let id: CGWindowID
    let pid: pid_t
    let bundle: String
    let owner: String
    let key: String
    let frame: CGRect
    let onScreen: Bool
    static let handleName = "Charge80Handle"
    static let separatorName = "Charge80Divider"
    static let badgeName = "MaiBanBadge"
    var isHandle = false
    var isBadge = false

    var belongsToAssistant: Bool { pid == getpid() || bundle == "local.charge80.app" }
    var isCharge: Bool { belongsToAssistant && !isHandle && !isBadge && key != Self.handleName && key != Self.separatorName }
    // A number of menu bar helpers have no icon or window of their own.
    // Resolve the actual running parent instead of opening the helper twice.
    var application: NSRunningApplication? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == bundle else { return nil }
        guard let path = app.bundleURL?.path,
              let end = path.range(of: ".app/Contents/")?.lowerBound else { return app }
        let parent = String(path[..<end]) + ".app"
        return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == parent } ?? app
    }
    var isSystem: Bool { bundle == "com.apple.controlcenter" || bundle == "com.apple.systemuiserver" }
    var isInput: Bool { bundle == "com.apple.TextInputMenuAgent" }
    var movable: Bool {
        !isHandle && !isBadge && !(isSystem && ["Clock","BentoBox","Siri","AudioVideoModule",""].contains(key))
    }

    private static let labels = [
        "BentoBox": ("控制中心", "switch.2"), "Clock": ("日期与时间", "clock"),
        "WiFi": ("无线局域网", "wifi"), "Battery": ("电池", "battery.75percent"),
        "Sound": ("声音", "speaker.wave.2.fill"), "NowPlaying": ("正在播放", "play.circle"),
        "Bluetooth": ("蓝牙", "wave.3.right"), "Spotlight": ("聚焦", "magnifyingglass"),
        "FocusModes": ("专注模式", "moon.fill"), "ScreenMirroring": ("屏幕镜像", "rectangle.on.rectangle"),
        "Siri": ("Siri", "waveform.circle"), "VPN": ("VPN", "network"),
        "UserSwitcher": ("用户", "person.crop.circle"), "AudioVideoModule": ("隐私指示器", "mic.circle")
    ]

    var label: String {
        if isHandle { return "展开与收起" }
        if isBadge { return "麦伴 · 快捷菜单" }
        if isCharge { return "麦伴 · 实时读数" }
        if isInput { return "输入法" }
        if isSystem { return Self.labels[key]?.0 ?? owner }
        return owner
    }

    var symbol: String? {
        if isHandle { return "chevron.left.circle.fill" }
        if isCharge { return "bolt.fill" }
        if isInput { return "keyboard" }
        if isSystem { return Self.labels[key]?.1 ?? "slider.horizontal.3" }
        return nil
    }
}

struct BarLayout: Equatable {
    var visible: [BarItem] = []
    var hidden: [BarItem] = []
    var divider: BarItem?
    var handle: BarItem?
    var badge: BarItem?
    let controls: MenuControlMode
    var rightEdge: CGFloat = 0
    var all: [BarItem] { hidden + visible }

    // Absence is safe only when explicitly requested. In particular, a
    // missing window during a display change is not the keyboard-only mode.
    var controlsPresent: Bool {
        (!controls.showsHandle || handle != nil) && (!controls.showsBadge || badge != nil)
    }

    var canCollapse: Bool {
        guard let divider, controlsPresent else { return false }
        let anchors = [handle, badge].compactMap { $0 }
        return anchors.allSatisfy { $0.onScreen && $0.frame.minX >= divider.frame.maxX - 1 }
    }

    init(items: [BarItem] = [], dividerID: CGWindowID? = nil, handleID: CGWindowID? = nil,
         badgeID: CGWindowID? = nil, rightEdge: CGFloat = 0, controls: MenuControlMode? = nil) {
        self.rightEdge = rightEdge
        self.controls = controls ?? (handleID == nil ? .cat : (badgeID == nil ? .arrow : .both))
        divider = items.first { $0.id == dividerID }
        for var item in items.sorted(by: { $0.frame.minX < $1.frame.minX }) where item.id != dividerID {
            // Removed NSStatusItems can remain in the window list. A stale
            // handle must never appear as another copy of the live meter.
            if item.belongsToAssistant {
                if item.key == BarItem.separatorName { continue }
                if item.key == BarItem.handleName && item.id != handleID &&
                    (controls != nil || handleID != nil || !item.onScreen) { continue }
                if item.key == BarItem.badgeName && item.id != badgeID &&
                    (controls != nil || badgeID != nil) { continue }
            }
            if item.id == handleID {
                item.isHandle = true
                handle = item
            }
            if item.id == badgeID || (item.key == BarItem.badgeName && item.belongsToAssistant) {
                item.isBadge = true
                badge = item
            }
            if let divider, item.frame.midX < divider.frame.minX {
                hidden.append(item)
            } else {
                visible.append(item)
            }
        }
    }

    /// Return the distance from the right edge after removing the current
    /// separator. The extra inset places it between items, not over a button.
    func position(hiddenCount: Int) -> Int? {
        let items = all
        guard let divider, controlsPresent, items.indices.contains(hiddenCount),
              !items.prefix(hiddenCount).contains(where: { !$0.movable }), rightEdge > 0 else { return nil }
        let target = items[hiddenCount]
        let remaining = rightEdge - target.frame.minX - (hiddenCount < hidden.count ? divider.frame.width : 0)
        return max(1, Int(remaining.rounded()) + 3)
    }

    // macOS may retain the large offset of a previously folded icon even
    // after expanding. Read only the two neighboring status-position keys.
    func preferredPosition(hiddenCount: Int, lookup: (BarItem) -> Int?) -> Int? {
        guard let estimate = position(hiddenCount: hiddenCount) else { return nil }
        let right = lookup(all[hiddenCount])
        let left = hiddenCount > 0 ? lookup(all[hiddenCount - 1]) : nil
        if let right, let left, left - right > 1 {
            if estimate > right && estimate < left { return estimate }
            return right + (left - right) / 2
        }
        if let right, estimate <= right { return right + 10 }
        if let left, estimate >= left { return max(1, left - 10) }
        return estimate
    }

    func placement(source: CGWindowID, before target: CGWindowID?, inHidden: Bool) -> BarMove? {
        guard let divider, let from = all.first(where: { $0.id == source }), from.movable,
              source != target, canCollapse else { return nil }
        let group = inHidden ? hidden : visible
        let next: BarItem
        if let target {
            guard let item = group.first(where: { $0.id == target }) else { return nil }
            next = item
        } else if inHidden {
            next = divider
        } else {
            // The clock and Control Center remain anchored to the right.
            guard let item = visible.reversed().prefix(while: { !$0.movable }).last ?? handle ?? badge else { return nil }
            next = item
        }
        let ordered = hidden + [divider] + visible
        guard let a = ordered.firstIndex(of: from), let b = ordered.firstIndex(of: next),
              a + 1 != b, next.key != "Clock" else { return nil }
        return BarMove(source: source, before: next.id, toHidden: inHidden)
    }
}

struct BarMove: Equatable {
    let source: CGWindowID
    let before: CGWindowID
    let toHidden: Bool

    func confirmed(in layout: BarLayout) -> Bool {
        guard let divider = layout.divider, layout.hidden.contains(where: { $0.id == source }) == toHidden else { return false }
        let items = layout.hidden + [divider] + layout.visible
        guard let index = items.firstIndex(where: { $0.id == source }) else { return false }
        return items.indices.contains(index + 1) && items[index + 1].id == before
    }
}

enum BarInventory {
    static let statusLayer = Int(CGWindowLevelForKey(.statusWindow))

    /// Membership uses only main-display metadata. Invisible, zero-origin
    /// extras are often
    /// inactive copies rather than the items currently in the menu bar.
    static func decode(_ info: [String: Any], display: CGRect, menuHeight: CGFloat) -> BarItem? {
        guard info[kCGWindowLayer as String] as? Int == statusLayer,
              let number = info[kCGWindowNumber as String] as? CGWindowID, number > 0,
              let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid > 0,
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds),
              rect.minY == display.minY, rect.height >= 16, rect.height <= max(50, menuHeight + 1),
              rect.width > 0, rect.width < 16000, rect.minX < display.maxX,
              rect.minX > display.minX - 16000 else { return nil }
        let onScreen = (info[kCGWindowIsOnscreen as String] as? Bool) ?? false
        guard onScreen || rect.minX != display.minX else { return nil }
        let key = info[kCGWindowName as String] as? String ?? ""
        let app = NSRunningApplication(processIdentifier: pid)
        let bundle = app?.bundleIdentifier ?? ""
        if bundle == "com.apple.controlcenter", key == "AudioVideoModule" { return nil }
        return BarItem(id: number, pid: pid, bundle: bundle,
                       owner: app?.localizedName ?? info[kCGWindowOwnerName as String] as? String ?? "菜单项",
                       key: key, frame: rect, onScreen: onScreen)
    }

    static func savedPosition(_ item: BarItem) -> Int? {
        guard !item.bundle.isEmpty else { return nil }
        let key = item.key.isEmpty && !item.isSystem ? "Item-0" : item.key
        guard !key.isEmpty, let pos = CFPreferencesCopyAppValue(
            ("NSStatusItem Preferred Position " + key) as CFString, item.bundle as CFString
        ) as? Int, (1...16000).contains(pos) else { return nil }
        return pos
    }

    // On an upgrade macOS moves the live status windows before refreshing
    // Control Center's saved distances. Only compensate for our own badge
    // when it improves alignment across the row, never for an isolated item.
    static func badgeOffset(items: [BarItem], badge: BarItem?, rightEdge: CGFloat,
                            positions: [CGFloat]) -> CGFloat {
        guard let badge, badge.onScreen else { return 0 }
        let distances = items.compactMap { item -> CGFloat? in
            guard item.bundle == "com.apple.controlcenter", item.onScreen,
                  item.frame.maxX <= badge.frame.minX + 1,
                  item.key != "AudioVideoModule", !(46...50).contains(item.frame.width) else { return nil }
            return rightEdge - item.frame.maxX
        }
        func matches(_ offset: CGFloat) -> Int {
            distances.filter { d in positions.contains { abs(d - offset - $0) < 6 } }.count
        }
        let shifted = matches(badge.frame.width)
        return shifted >= 2 && shifted > matches(0) ? badge.frame.width : 0
    }

    @MainActor static func current(dividerID: CGWindowID?, handleID: CGWindowID?, badgeID: CGWindowID? = nil,
                                   controls: MenuControlMode? = nil) -> BarLayout {
        let display = CGDisplayBounds(CGMainDisplayID())
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let height = NSStatusBar.system.thickness
        let items = list.compactMap { decode($0, display: display, menuHeight: height) }
        let controlCenter = UserDefaults(suiteName: "com.apple.controlcenter")
        let titles = ["BentoBox","Battery","Sound","WiFi","NowPlaying","Bluetooth",
                      "FocusModes","ScreenMirroring","Spotlight","UserSwitcher","AudioVideoModule"]
        // Window names can be redacted by macOS. Use a known position only
        // when the system also marks that module as visible.
        var known: [(String, CGFloat)] = []
        for title in titles where controlCenter?.bool(forKey: "NSStatusItem Visible " + title) == true {
            let x = controlCenter?.integer(forKey: "NSStatusItem Preferred Position " + title) ?? 0
            if x > 0 { known.append((title,CGFloat(x))) }
        }
        let badge = items.first { $0.id == badgeID || (controls == nil && $0.belongsToAssistant && $0.key == BarItem.badgeName) }
        let offset = badgeOffset(items:items, badge:badge, rightEdge:display.maxX,
                                 positions:known.filter { $0.0 != "AudioVideoModule" }.map { $0.1 })
        let entries = items.compactMap { item -> BarItem? in
            guard item.id != dividerID, item.id != handleID else { return item }
            if item.frame.width > 750 { return nil }
            // A real menu item can sit behind the notch even on the
            // visible side. Keep it in its actual section in the editor.
            guard item.bundle == "com.apple.controlcenter", item.key.isEmpty else { return item }
            let leftOfBadge = badge.map { item.frame.maxX <= $0.frame.minX + 1 } ?? false
            let distance = display.maxX - item.frame.maxX - (leftOfBadge ? offset : 0)
            let key = abs(distance) < 5 && item.frame.width > 60 ? "Clock" :
                known.first(where: { abs($0.1 - distance) < 6 })?.0 ?? ""
            // macOS can relocate its temporary privacy indicator as the
            // divider changes width. It is never a user-arrangeable app.
            if key == "AudioVideoModule" { return nil }
            if key.isEmpty {
                if !item.onScreen && item.frame.minX >= display.midX { return nil }
                if (46...50).contains(item.frame.width),
                   known.contains(where: { $0.0 == "AudioVideoModule" && abs($0.1 - distance) < 90 }) {
                    return nil
                }
            }
            return BarItem(id: item.id, pid: item.pid, bundle: item.bundle, owner: item.owner,
                           key: key, frame: item.frame, onScreen: item.onScreen)
        }
        return BarLayout(items: entries, dividerID: dividerID, handleID: handleID, badgeID: badgeID,
                         rightEdge: display.maxX, controls: controls)
    }
}
