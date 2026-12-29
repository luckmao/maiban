import SwiftUI
import Combine

@MainActor
final class BarManager: NSObject, ObservableObject {
    static let handleName = BarItem.handleName
    static let separatorName = BarItem.separatorName
    static let foldedLength: CGFloat = 5000
    static let intervals = [0, 5, 10, 15, 30, 60]
    static func positionKey(_ name: String) -> String { "NSStatusItem Preferred Position " + name }

    // AppKit can clear its autosave key asynchronously after removeStatusItem.
    // Remember only our optional controls. A new Command-drag always wins.
    static func controlPosition(_ name: String, in prefs: UserDefaults) -> Int? {
        if let live = prefs.object(forKey: positionKey(name)) as? Int { return live }
        return prefs.object(forKey: "lastControlPosition." + name) as? Int
    }

    @Published private(set) var controlMode: MenuControlMode
    @Published private(set) var shortcutWarning: String?
    @Published private(set) var enabled: Bool
    @Published private(set) var blocked = false
    @Published private(set) var expanded = true
    @Published private(set) var layout = BarLayout()
    @Published private(set) var authorized = false
    @Published private(set) var busy = false
    @Published var notice: String?
    @Published var interval: Int {
        didSet {
            defaults.set(interval, forKey: "barSeconds")
            scheduleRehide()
        }
    }
    @Published var shelfEnabled: Bool {
        didSet {
            defaults.set(shelfEnabled, forKey: "barShelf")
            if !shelfEnabled { shelf.close() }
        }
    }
    @Published private(set) var hotkey: Bool
    var openPage: ((AssistantPage) -> Void)?
    var theme: () -> Theme = { .initial }

    private let defaults: UserDefaults
    private let shortcut: BarKeyBinding
    let artwork = BarArtwork()
    var dragging = false
    private var shelfTimer: Timer?
    private var shelfResize: AnyCancellable?
    private let shelf = NSPopover()
    private let shelfAnchor = TemporaryMenuAnchor()
    let quickMenu = QuickMenu()
    private var meter: NSStatusItem?
    private var meterBinding: StatusMeter?
    // Never recreate the meter or divider when changing the control buttons.
    private var badge: NSStatusItem?
    private var handle: NSStatusItem?
    private var divider: NSStatusItem?
    private var autoHide: Timer?
    private var editorTimer: Timer?
    private var observers = Set<AnyCancellable>()
    private var pending: Task<Void, Never>?
    var active: Bool { enabled && !blocked }
    var ready: Bool { active && layout.divider != nil && layout.controlsPresent }
    var keyboardOnly: Bool { controlMode == .hidden }

    init(defaults: UserDefaults = .standard, initialLayout: BarLayout = BarLayout(),
         shortcut: BarKeyBinding? = nil) {
        self.shortcut = shortcut ?? BarShortcut()
        controlMode = MenuControlMode.saved(in: defaults)
        self.defaults = defaults
        layout = initialLayout
        expanded = (initialLayout.divider?.frame.width ?? 0) < Self.foldedLength
        enabled = defaults.bool(forKey: "barEnabled")
        let saved = defaults.object(forKey: "barSeconds") as? Int ?? 15
        interval = Self.intervals.contains(saved) ? saved : 15
        shelfEnabled = defaults.object(forKey: "barShelf") as? Bool ?? true
        hotkey = defaults.bool(forKey: "barHotKey")
        super.init()
        shelf.delegate = self
    }

    func start() {
        // Keep the previous MenuBarExtra autosave name and insertion order.
        meter = makeItem(name:"Item-0",width:67)
        if let button = meter?.button {
            button.target = self
            button.action = #selector(pressBadge(_:))
            button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.publisher(for: name).filter { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                return app?.bundleIdentifier == "com.jordanbaird.Ice" || app?.bundleIdentifier == "local.charge80.app"
            }.receive(on: RunLoop.main).sink { [weak self] _ in self?.reconcile() }.store(in: &observers)
        }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.didWakeNotification))
            .debounce(for: .milliseconds(600), scheduler: RunLoop.main).sink { [weak self] _ in
                guard let self, self.active else { return }
                self.refresh()
                if !self.layout.canCollapse { self.setExpanded(true) }
            }.store(in: &observers)
        reconcile()
    }

    func stop() {
        observers.removeAll()
        quickMenu.close()
        meterBinding = nil
        remove(meter,name:"Item-0")
        meter = nil
        watchEditor(false)
        detach()
        shortcut.remove()
        remove(handle, name: Self.handleName)
        handle = nil
        remove(badge, name: BarItem.badgeName)
        badge = nil
    }

    func setEnabled(_ on: Bool) {
        guard !busy else { return }
        defaults.set(on, forKey: "barEnabled")
        enabled = on
        notice = nil
        reconcile()
    }

    func setControlMode(_ mode: MenuControlMode) {
        guard !busy, !dragging, mode != controlMode else { return }
        // Register before removing the last status button. Keep the current
        // mode and its entry points if another app owns the shortcut.
        guard configureShortcut(for: mode, optional: hotkey) else { return }
        controlMode = mode
        defaults.set(mode.rawValue, forKey: MenuControlMode.key)
        notice = nil
        if meter != nil { syncControls() }
    }

    private func reconcile() {
        let conflict = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.jordanbaird.Ice").isEmpty
        let preview = Bundle.main.bundleIdentifier == "local.charge80.preview"
        let previous = blocked
        blocked = conflict || (preview && !NSRunningApplication.runningApplications(withBundleIdentifier: "local.charge80.app").isEmpty)
        restoreShortcut()
        guard previous != blocked || (divider != nil) != active ||
            (badge != nil) != controlMode.showsBadge || (handle != nil) != controlMode.showsHandle else { return }
        syncControls()
    }

    private func syncControls() {
        quickMenu.close()
        shelf.close()
        if !active && divider != nil { detach() }
        if controlMode.showsBadge {
            installBadge()
        } else {
            remove(badge, name: BarItem.badgeName)
            badge = nil
        }
        if controlMode.showsHandle {
            if handle == nil {
                handle = makeItem(name: Self.handleName, width: 17, position: 193)
                handle?.button?.target = self
                handle?.button?.action = #selector(pressHandle(_:))
                handle?.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
        } else {
            remove(handle, name: Self.handleName)
            handle = nil
        }
        let newDivider = active && divider == nil
        if newDivider { installDivider() }
        updateIcon()
        // AppKit commits status-window positions asynchronously. Preserve a
        // deliberate expansion on a live switch and recheck the new anchors.
        later { [weak self] in
            guard let self else { return }
            self.refresh()
            self.refreshArtwork()
            guard self.active else { return }
            if !self.layout.canCollapse {
                self.setExpanded(true)
            } else if newDivider && !self.layout.hidden.isEmpty {
                self.setExpanded(false)
            } else if self.expanded {
                self.scheduleRehide()
            }
        }
    }

    private func makeItem(name: String, width: CGFloat, position: Int? = nil) -> NSStatusItem {
        let key = Self.positionKey(name)
        let preferred = Self.controlPosition(name, in: defaults) ?? position
        let item = NSStatusBar.system.statusItem(withLength: width)
        if let preferred { defaults.set(preferred, forKey: key) }
        item.autosaveName = name
        item.isVisible = true
        return item
    }

    static func badgePosition(arrow: Int?, divider: Int?) -> Int {
        // Saved offsets are measured from the trailing edge of the menu.
        let arrow = arrow.flatMap { (1...1600).contains($0) ? $0 : nil } ?? 193
        let boundary = divider.flatMap { $0 > 0 ? $0 : nil } ?? arrow
        return max(1, min(arrow, boundary, 193) - 8)
    }

    private func installBadge() {
        guard badge == nil else { return }
        func position(_ key: String) -> Int? { Self.controlPosition(key, in: defaults) }
        let offset = Self.badgePosition(arrow:position(Self.handleName),divider:position(Self.separatorName))
        let item = makeItem(name:BarItem.badgeName,width:MaiMark.statusSide,position:offset)
        badge = item
        guard let button = item.button else { return }
        button.image = MaiMark.statusImage
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.target = self
        button.action = #selector(pressBadge(_:))
        button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        button.setAccessibilityLabel("麦伴 · 快捷菜单")
    }

    func bindMeter(model: ChargeModel, monitor: DeviceMonitor) {
        guard let meter else { return }
        meterBinding = StatusMeter(item:meter,model:model,monitor:monitor,defaults:defaults)
        model.$theme.removeDuplicates().sink { [weak self] in
            self?.quickMenu.applyTheme($0)
        }.store(in:&observers)
    }

    private func onScreenButton(_ item: NSStatusItem?) -> NSStatusBarButton? {
        guard let button = item?.button, let window = button.window, window.isVisible,
              let screen = window.screen, screen.frame.contains(NSPoint(x:window.frame.midX,y:window.frame.midY)) else { return nil }
        return button
    }

    func presentQuickMenu() {
        shelf.close()
        if let button = onScreenButton(badge) ?? onScreenButton(handle) ?? onScreenButton(meter) {
            quickMenu.present(at:button,toggle:false)
        } else {
            quickMenu.presentFromKeyboard()
        }
        if !quickMenu.isShown { dashboard() }
    }

    private var secondaryClick: Bool {
        NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    }

    @objc private func pressBadge(_ button: NSStatusBarButton) {
        shelf.close()
        if secondaryClick {
            quickMenu.close()
            if button === badge?.button, active {
                toggle()
                return
            }
            let menu = NSMenu(title:Product.name)
            for page in AssistantPage.allCases {
                if page == .settings { menu.addItem(.separator()) }
                let entry = menu.addItem(withTitle:page.rawValue,action:#selector(choosePage(_:)),keyEquivalent:"")
                entry.target = self
                entry.representedObject = page.rawValue
                entry.image = NSImage(systemSymbolName:page.symbol,accessibilityDescription:nil)
            }
            menu.popUp(positioning:nil,at:.init(x:0,y:button.bounds.maxY+4),in:button)
        } else {
            quickMenu.present(at:button)
        }
    }

    @objc private func choosePage(_ item: NSMenuItem) {
        guard let name = item.representedObject as? String, let page = AssistantPage(rawValue:name) else { return }
        openPage?(page)
    }

    private func installDivider() {
        let item = makeItem(name: Self.separatorName, width: 8)
        divider = item
        item.button?.target = self
        item.button?.action = #selector(pressHandle(_:))
        item.button?.sendAction(on: [.leftMouseUp,.rightMouseUp])
        item.button?.toolTip = "按住 ⌘ 拖动分界线，左侧图标将收起"
        item.button?.setAccessibilityLabel("隐藏区分界线")
    }

    private func remove(_ item: NSStatusItem?, name: String) {
        guard let item else { return }
        let key = Self.positionKey(name)
        let position = defaults.object(forKey: key)
        if let position, name == Self.handleName || name == BarItem.badgeName {
            defaults.set(position, forKey: "lastControlPosition." + name)
        }
        NSStatusBar.system.removeStatusItem(item)
        if let position { defaults.set(position, forKey: key) }
    }

    private func detach() {
        pending?.cancel()
        autoHide?.invalidate()
        shelf.close()
        remove(divider, name: Self.separatorName)
        divider = nil
        expanded = true
        busy = false
        layout = BarLayout()
    }

    private func later(_ action: @escaping @MainActor () -> Void) {
        pending?.cancel()
        pending = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
            action()
        }
    }

    private static let line: NSImage = {
        let image = NSImage(size: NSSize(width: 8, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 3, y: 0, width: 2, height: 16), xRadius: 1, yRadius: 1).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "分界线"
        return image
    }()

    private func updateIcon() {
        let title = expanded ? "收起隐藏区" : "展开隐藏区"
        let menuTip = "麦伴  ·  点按打开仪表盘  ·  右键选择工具"
        badge?.button?.setAccessibilityHelp(active ? "麦伴  ·  点按打开仪表盘  ·  右键" + title : menuTip)
        guard active else {
            handle?.button?.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "麦伴 · 快捷菜单")
            handle?.button?.setAccessibilityLabel("麦伴 · 快捷菜单")
            handle?.button?.setAccessibilityHelp(menuTip)
            return
        }
        let image = NSImage(systemSymbolName: expanded ? "chevron.right" : "chevron.left", accessibilityDescription: title)
        handle?.button?.image = image?.withSymbolConfiguration(.init(pointSize: 13, weight: .semibold))
        handle?.button?.setAccessibilityLabel(title)
        handle?.button?.setAccessibilityHelp(title + "  ·  右键设置  ·  ⌥ 点按打开麦伴")
        divider?.length = expanded ? 8 : Self.foldedLength
        divider?.button?.image = expanded ? Self.line : nil
        divider?.button?.appearsDisabled = false
        divider?.button?.isEnabled = expanded
    }

    func refresh() {
        let current = BarInventory.current(dividerID: divider?.button?.window.map { CGWindowID($0.windowNumber) },
                                           handleID: handle?.button?.window.map { CGWindowID($0.windowNumber) },
                                           badgeID: badge?.button?.window.map { CGWindowID($0.windowNumber) },
                                           controls: controlMode)
        if current != layout { layout = current }
        let allowed = BarDrag.permitted
        if allowed != authorized {
            authorized = allowed
            if allowed { notice = nil }
        }
    }

    func watchEditor(_ open: Bool) {
        editorTimer?.invalidate()
        editorTimer = nil
        if !open {
            dragging = false
            if !shelf.isShown { artwork.stop() }
            return
        }
        refresh()
        editorTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.editorTimer != nil, !self.busy, !self.dragging else { return }
                self.refresh()
                self.refreshArtwork()
                if self.ready, !self.layout.canCollapse, !self.expanded { self.setExpanded(true) }
            }
        }
        refreshArtwork()
    }

    func refreshArtwork() {
        guard !dragging, !busy else { return }
        if editorTimer != nil { artwork.refresh(layout.all) }
        else if shelf.isShown { artwork.refresh(layout.shelfItems) }
        else { artwork.stop() }
    }

    @objc private func pressHandle(_ handleButton: NSStatusBarButton) {
        guard active else { pressBadge(handleButton); return }
        quickMenu.close()
        if secondaryClick {
            shelf.close()
            let menu = NSMenu()
            for (title, action) in [("打开麦伴", #selector(dashboard)),
                                    ("菜单栏管理…", #selector(settings)),
                                    (expanded ? "收起隐藏区" : "展开隐藏区", #selector(toggle))] {
                menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
            }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: handleButton.bounds.maxY + 4), in: handleButton)
        } else if NSApp.currentEvent?.modifierFlags.contains(.option) == true {
            dashboard()
        } else {
            toggle()
        }
    }

    @objc func dashboard() { shelf.close(); openPage?(.home) }
    @objc func settings() { shelf.close(); openPage?(.menu) }
    @objc func toggle() {
        quickMenu.close()
        setExpanded(!expanded, showShelf: true)
    }

    func setExpanded(_ on: Bool, showShelf: Bool = false) {
        guard active, !busy else { return }
        refresh()
        if !on && !layout.canCollapse {
            notice = "请按住 ⌘，把分界线拖到麦伴入口左侧再收起。"
            return
        }
        notice = nil
        shelf.close()
        expanded = on
        updateIcon()
        scheduleRehide()
        later { [weak self] in
            guard let self, self.active else { return }
            self.refresh()
            if !self.expanded, !self.layout.canCollapse {
                self.setExpanded(true)
                self.notice = "已自动展开，请把麦伴入口留在分界线右侧。"
            } else if self.expanded, showShelf, !self.quickMenu.isShown, self.shelfEnabled, !self.layout.shelfItems.isEmpty,
                      let button = self.onScreenButton(self.handle) ?? self.onScreenButton(self.badge)
                        ?? self.onScreenButton(self.divider) ?? self.onScreenButton(self.meter) ?? self.shelfAnchor.show() {
                self.shelf.behavior = .transient
                self.shelf.animates = false
                let host = NSHostingController(rootView: BarShelf(bar:self,theme:self.theme()))
                self.shelf.contentViewController = host
                self.shelf.contentSize = host.view.fittingSize
                self.shelf.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
                if !self.shelf.isShown { self.shelfAnchor.hide() }
                self.fitShelf()
            }
        }
    }

    private func scheduleRehide() {
        autoHide?.invalidate()
        guard active, expanded, interval > 0 else { return }
        autoHide = Timer.scheduledTimer(withTimeInterval: Double(interval), repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.expanded else { return }
                let point = NSEvent.mouseLocation
                let overMenu = NSScreen.screens.contains { screen in
                    screen.frame.contains(point) && screen.frame.maxY - point.y <= max(screen.safeAreaInsets.top + 6, NSStatusBar.system.thickness)
                }
                if self.busy || self.dragging || NSEvent.pressedMouseButtons != 0 || NSEvent.modifierFlags.contains(.command)
                    || overMenu || (self.shelf.isShown && self.shelf.contentViewController?.view.window?.frame.contains(point) == true) {
                    self.scheduleRehide()
                } else {
                    self.setExpanded(false)
                }
            }
        }
    }

    func setHotkey(_ on: Bool) {
        guard !keyboardOnly else { return }
        guard configureShortcut(for: controlMode, optional: on) else {
            notice = shortcutWarning
            return
        }
        notice = nil
        hotkey = on
        defaults.set(on, forKey: "barHotKey")
    }

    func restoreShortcut() {
        if !configureShortcut(for: controlMode, optional: hotkey) {
            if keyboardOnly {
                controlMode = .cat
                defaults.set(controlMode.rawValue, forKey: MenuControlMode.key)
            } else {
                hotkey = false
                notice = shortcutWarning
            }
        }
    }

    private func configureShortcut(for mode: MenuControlMode, optional: Bool) -> Bool {
        shortcutWarning = nil
        guard mode == .hidden || (active && optional) else {
            shortcut.remove()
            return true
        }
        if shortcut.installed { return true }
        let ok = shortcut.install { [weak self] in self?.handleShortcut() }
        if !ok {
            shortcutWarning = "快捷键 ⌃⌥M 已被占用，已保留菜单栏入口。请先解除快捷键冲突。"
        }
        return ok
    }

    func handleShortcut() {
        if keyboardOnly {
            if quickMenu.isShown { quickMenu.close() }
            else { presentQuickMenu() }
        } else if active && hotkey {
            toggle()
        }
    }

    func openExtra(_ item: BarItem) {
        shelf.close()
        refresh()
        guard let live = layout.all.first(where:{ $0.id == item.id && $0.pid == item.pid && $0.bundle == item.bundle }),
              !live.isHandle, !live.isBadge else { return }
        if live.isCharge { presentQuickMenu(); return }
        if BarDrag.permitted && BarExtraAction.press(live) { return }
        if live.isSystem || live.isInput {
            settings()
            notice = "「\(live.label)」未提供菜单操作，可将它拖到常显区右侧。"
        } else {
            launch(live)
        }
    }

    func launch(_ item: BarItem) {
        shelf.close()
        if item.isCharge || item.isBadge { presentQuickMenu(); return }
        guard let app = item.application, !item.isSystem, !item.isInput, let url = app.bundleURL else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = false
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }
}

extension BarManager {
    /// Reinsert our own separator using AppKit's saved distance from the
    /// trailing edge. No writes to other apps, including when a move fails.
    func adjust(by delta: Int) {
        guard ready, !busy, abs(delta) == 1 else { return }
        refresh()
        moveBoundary(to: layout.hidden.count + delta)
    }

    func foldOverflow() {
        guard ready, !busy else { return }
        let before = layout.leadingOverflow.map(\.id)
        refresh()
        guard !before.isEmpty, before == layout.leadingOverflow.map(\.id) else { return }
        moveBoundary(to: layout.hidden.count + before.count, fold: true)
    }

    private func moveBoundary(to count: Int, fold: Bool = false) {
        guard let position = layout.preferredPosition(hiddenCount: count, lookup: BarInventory.savedPosition) else { return }
        let expected = Array(layout.all.prefix(count)).map(\.id)
        let old = layout.hidden.map(\.id)
        let previous = defaults.object(forKey: Self.positionKey(Self.separatorName)) as? Int ?? layout.position(hiddenCount: old.count)
        let collapsed = !expanded
        shelf.close()
        notice = nil
        busy = true
        autoHide?.invalidate()
        func place(_ offset: Int) {
            remove(divider, name: Self.separatorName)
            defaults.set(offset, forKey: Self.positionKey(Self.separatorName))
            installDivider()
            expanded = true
            updateIcon()
        }
        place(position)
        later { [weak self] in
            guard let self, self.active else { return }
            self.refresh()
            if self.layout.hidden.map(\.id) != expected || !self.layout.canCollapse {
                if let previous { place(previous) }
                self.later { [weak self] in
                    guard let self, self.active else { return }
                    self.busy = false
                    self.setExpanded(!collapsed || !self.layout.canCollapse)
                    self.notice = "分区未变更。可以展开后按住 ⌘ 拖动顶部分界线。"
                }
            } else {
                self.busy = false
                self.setExpanded((!fold && !collapsed) || count == 0)
            }
        }
    }

    func drop(_ id: CGWindowID, before target: CGWindowID?, hidden: Bool) -> Bool {
        guard ready, !busy, let original = layout.all.first(where: { $0.id == id }) else { return false }
        refresh()
        guard let move = layout.placement(source:id,before:target,inHidden:hidden),
              let targetItem = (layout.all + [layout.divider].compactMap { $0 }).first(where: { $0.id == move.before }),
              layout.all.contains(where: { $0.id == original.id && $0.pid == original.pid }) else { return false }
        if hidden, layout.visible.first?.id == id, target == nil {
            adjust(by: 1)
            return true
        }
        if !hidden, layout.hidden.last?.id == id, target == layout.visible.first?.id {
            adjust(by: -1)
            return true
        }
        guard BarDrag.permitted else {
            notice = "跨位置拖动需要辅助功能权限。也可用分区按钮调整分界，或在顶部按住 ⌘ 拖动。"
            return false
        }
        let collapsed = !expanded
        pending?.cancel()
        shelf.close()
        notice = nil
        busy = true
        autoHide?.invalidate()
        if collapsed {
            expanded = true
            updateIcon()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(collapsed ? 340 : 70))
            guard let self, self.active, self.busy else { return }
            self.refresh()
            let baseline = self.layout
            let ids = baseline.all.map(\.id)
            if baseline.placement(source:id,before:target,inHidden:hidden) == move,
               baseline.all.contains(where: { $0.id == id && $0.pid == original.pid }),
               (baseline.all + [baseline.divider].compactMap { $0 }).contains(where: {
                   $0.id == targetItem.id && $0.pid == targetItem.pid
               }) {
                _ = await BarDrag.apply(move, layout: baseline)
                // Wait for WindowServer to commit. A posted gesture alone
                // is never interpreted as a successful move.
                for _ in 0..<8 {
                    try? await Task.sleep(for: .milliseconds(85))
                    guard self.active, self.busy else { return }
                    self.refresh()
                    if move.confirmed(in:self.layout) { break }
                }
            }
            guard self.active else { return }
            self.busy = false
            let confirmed = move.confirmed(in:self.layout)
            self.setExpanded(!collapsed || self.layout.hidden.isEmpty || !self.layout.canCollapse)
            if !confirmed {
                self.notice = self.layout.all.map(\.id) == ids
                    ? "macOS 没有移动「\(original.label)」。可右键选择移动方式，或把顶端放不下的项目一起收起。"
                    : "菜单项刚刚发生变化，已按 macOS 的实际顺序更新。"
            }
        }
        return true
    }
}

extension BarManager: NSPopoverDelegate {
    // A privacy indicator or a changing status title can cause AppKit to
    // widen a visible popover without moving its original left edge.
    private func fitShelf() {
        guard shelf.isShown, let panel = shelf.contentViewController?.view.window,
              let screen = panel.screen ?? handle?.button?.window?.screen ?? badge?.button?.window?.screen else { return }
        let x = BarStrip.shelfX(panel.frame, inside:screen.visibleFrame)
        if abs(panel.frame.minX - x) > 0.5 {
            panel.setFrameOrigin(NSPoint(x:x,y:panel.frame.minY))
        }
    }

    func popoverDidShow(_ notification: Notification) {
        if let window = shelf.contentViewController?.view.window {
            shelfResize = NotificationCenter.default.publisher(for:NSWindow.didResizeNotification,object:window)
                .receive(on:RunLoop.main).sink { [weak self] _ in self?.fitShelf() }
        }
        DispatchQueue.main.async { [weak self] in self?.fitShelf() }
        refreshArtwork()
        shelfTimer?.invalidate()
        shelfTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.shelf.isShown, !self.busy else { return }
                self.fitShelf()
                guard self.editorTimer == nil else { return }
                self.refresh()
                self.refreshArtwork()
            }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        shelfAnchor.hide()
        shelfResize = nil
        shelfTimer?.invalidate()
        shelfTimer = nil
        if editorTimer == nil { artwork.stop() }
    }
}
