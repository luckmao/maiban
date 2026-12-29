import SwiftUI
import ServiceManagement
import Combine

enum MenuMetric: String, CaseIterable, Identifiable {
    case cpu = "电量和 CPU 温度", gpu = "电量和 GPU 温度", battery = "电量和电池温度", none = "仅电量"
    case activity = "CPU 与上下行网速"
    var id: Self { self }

    func title(percent: Int?, sample: ThermalSample?) -> String {
        let power = percent.map { "\($0)%" } ?? "—%"
        let group: SensorGroup
        switch self {
        case .cpu: group = .cpu
        case .gpu: group = .gpu
        case .battery: group = .battery
        case .none: return power
        case .activity: return "CPU · ↑↓"
        }
        let degrees = sample?.temperatures[group].map { "\(Int($0.average.rounded()))°" } ?? "—°"
        return "\(power) · \(degrees)"
    }
}

@MainActor
final class ChargeModel: ObservableObject {
    private let defaults: UserDefaults
    @Published var theme: Theme {
        didSet {
            if theme != oldValue { defaults.set(theme.rawValue, forKey: Theme.preferenceKey) }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = Theme.saved(in: defaults)
    }

    @Published var status: BatteryStatus?
    @Published var fallbackPercent: Int?
    @Published var error: String?
    @Published var busy = false
    @Published var login = false
    @Published var history = ThermalHistory()
    private let monitor = SensorMonitor()
    private var sampling = false
    private var resetPending = false
    private var timer: Timer?
    private var live = false
    private var lastStatusRead = -Double.infinity
    var percent: Int? { fallbackPercent ?? status?.battery.currentChargePercent }
    var latest: ThermalSample? { history.samples.last }

    func start() {
        guard timer == nil else { return }
        login = SMAppService.mainApp.status == .enabled
        scheduleSamples()
    }

    enum PanelKind { case menu, window }

    func setLive(_ needed: Bool) {
        guard live != needed else { return }
        live = needed
        scheduleSamples()
    }

    // One wakeup for the thermal reading and percentage. Charging protection
    // runs independently in the daemon even when this UI isn't running.
    private func scheduleSamples() {
        timer?.invalidate()
        let interval: TimeInterval = live ? 5 : 30
        let task = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        task.fireDate = Date().addingTimeInterval(interval)
        task.tolerance = interval * 0.1
        RunLoop.main.add(task, forMode: .common)
        timer = task
        if latest == nil || live { tick(opening: live) }
    }

    private func tick(opening: Bool = false) {
        if live {
            let age = ProcessInfo.processInfo.systemUptime - lastStatusRead
            if age >= (opening ? 2 : 29) { perform(nil) }
        }
        if opening, let latest, (0..<1).contains(Date().timeIntervalSince(latest.time)) { return }
        readSensors()
    }

    func refresh(afterWake: Bool = false) {
        if afterWake { resetPending = true }
        readSensors()
        if live || !afterWake { perform(nil) }
    }

    private func readSensors() {
        guard !sampling else { return }
        sampling = true
        let reset = resetPending
        resetPending = false
        Task {
            let reading = await monitor.sample(reset: reset)
            // The menu bar needs only a percentage. Query the helper for the
            // complete charging state on open, on commands, or if IOKit fails.
            if !live && !busy {
                if let value = await monitor.percent() {
                    if !live && !busy && fallbackPercent != value { fallbackPercent = value }
                } else if !live {
                    perform(nil)
                }
            }
            sampling = false
            if resetPending {
                readSensors()
            } else {
                history.append(reading)
            }
        }
    }

    func perform(_ command: ChargeCommand?) {
        guard !busy else { return }
        if let command {
            guard command.arguments != nil, status?.compatibility.chargingControl == true else { return }
            if case let .limit(value) = command, status?.availableLimits.contains(value) != true { return }
        }
        busy = true
        Task {
            let result = await Task.detached { () -> (BatteryStatus?, Int?, String?) in
                var failure: String?
                if let args = command?.arguments {
                    do { _ = try Backend.run(args) }
                    catch { failure = error.localizedDescription }
                }
                do {
                    let data = try Backend.run(["status", "--json"])
                    return (try JSONDecoder().decode(BatteryStatus.self, from: data), nil, failure)
                } catch {
                    return (nil, SystemBattery.percent(), failure ?? error.localizedDescription)
                }
            }.value
            lastStatusRead = ProcessInfo.processInfo.systemUptime
            if status != result.0 { status = result.0 }
            if fallbackPercent != result.1 { fallbackPercent = result.1 }
            if error != result.2 { error = result.2 }
            busy = false
        }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
        } catch { self.error = "登录启动设置失败：\(error.localizedDescription)" }
    }
}

@MainActor
final class ChargeAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = ChargeModel()
    let bar = BarManager()
    let monitor = DeviceMonitor()
    let navigation = Navigation()
    private var window: NSWindow?
    private var lastFrame: CGRect?
    private var windowTheme: AnyCancellable?
    private var routeObserver: AnyCancellable?
    private var panelVisible = false
    private var menuVisible = false
    private var layoutTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        bar.openPage = { [weak self] page in self?.showPanel(page) }
        bar.theme = { [weak self] in self?.model.theme ?? .initial }
        bar.quickMenu.content = { [weak self] in
            guard let self else { return nil }
            return MiniPanel(model:self.model,monitor:self.monitor,bar:self.bar) { [weak self] page in
                self?.showPanel(page)
            }
        }
        bar.quickMenu.visibility = { [weak self] in self?.visible($0,panel:.menu) }
        bar.start()
        bar.bindMeter(model:model,monitor:monitor)
        routeObserver = navigation.$page.removeDuplicates().sink { [weak self] page in
            self?.updateMonitors(page)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        let launch = NSAppleEventManager.shared().currentAppleEvent
        let login = AEKeyword(keyAELaunchedAsLogInItem)
        if launch?.paramDescriptor(forKeyword:login) == nil &&
            launch?.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue != login {
            // Wait for the status bar to place the items, including the separator.
            DispatchQueue.main.asyncAfter(deadline:.now() + 0.5) { [weak self] in
                guard let self, !self.panelVisible, !self.menuVisible else { return }
                self.bar.presentQuickMenu()
            }
        }
    }

    @objc private func wake() {
        model.refresh(afterWake: true)
        monitor.restart()
    }

    func showPanel(_ page: AssistantPage) {
        bar.quickMenu.close()
        navigation.page = page
        if window == nil {
            let panel = AssistantWindow(model:model,navigation:navigation,monitor:monitor,bar:bar)
            let view = NSHostingView(rootView: panel)
            view.sizingOptions = []
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: AssistantWindow.size),
                                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = Product.name
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            windowTheme = model.$theme.removeDuplicates().sink { [weak window] theme in
                if let window { theme.apply(to:window) }
            }
            window.contentView = view
            window.isReleasedWhenClosed = false
            window.delegate = self
            if let frame = lastFrame, NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) {
                window.setFrame(frame,display:false)
            } else {
                window.center()
            }
            self.window = window
        }
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        visible(true, panel: .window)
    }

    func visible(_ visible: Bool, panel: ChargeModel.PanelKind) {
        if panel == .window { panelVisible = visible } else { menuVisible = visible }
        updateMonitors(navigation.page)
    }

    private func updateMonitors(_ page: AssistantPage) {
        let demand = MonitorDemand(menu: menuVisible, window: panelVisible ? page : nil)
        model.setLive(demand.live)
        monitor.observe(demand)
        let editing = panelVisible && page == .menu
        bar.watchEditor(editing)
        layoutTimer?.invalidate()
        layoutTimer = nil
        guard !editing, menuVisible || (panelVisible && page == .home) else { return }
        if bar.active && !bar.busy { bar.refresh() }
        let timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.bar.active, !self.bar.busy else { return }
                self.bar.refresh()
            }
        }
        timer.tolerance = 3
        layoutTimer = timer
    }

    func applicationWillTerminate(_ notification: Notification) { bar.stop() }
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        visible(false,panel:.window)
        lastFrame = closing.frame
        windowTheme = nil
        window = nil
    }
    func windowDidMiniaturize(_ notification: Notification) { visible(false,panel:.window) }
    func windowDidDeminiaturize(_ notification: Notification) { visible(true,panel:.window) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window, window.isVisible || window.isMiniaturized {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
        } else {
            bar.presentQuickMenu()
        }
        return true
    }
}

// Local key equivalents also work when AppKit delivers a key directly to
// a focused window instead of routing it through the global hot key.
private struct MenuCommands: Commands {
    @ObservedObject var bar: BarManager
    var body: some Commands {
        CommandGroup(after: .appSettings) {
            if bar.keyboardOnly || (bar.active && bar.hotkey) {
                Button(bar.keyboardOnly ? "显示或隐藏麦伴" : "展开或收起隐藏区", action: bar.handleShortcut)
                    .keyboardShortcut("m", modifiers: [.control, .option])
            }
        }
    }
}

@main
struct Charge80App: App {
    @NSApplicationDelegateAdaptor(ChargeAppDelegate.self) private var delegate

    var body: some Scene {
        // AppKit owns the status items and their shared, anchored menu.
        Settings { EmptyView() }
            .commands { MenuCommands(bar: delegate.bar) }
    }
}
