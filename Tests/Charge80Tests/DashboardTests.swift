import SwiftUI
import XCTest
@testable import Charge80

final class DashboardTests: XCTestCase {
    func testRatesUseDeltasAndResetSafely() {
        let initial = CPUTicks(user: UInt32.max - 1, system: 2, idle: 50, nice: 1)
        XCTAssertNil(initial.usage(since: initial))
        let usage = CPUTicks(user: 0, system: 3, idle: 56, nice: 2).usage(since: initial)
        XCTAssertEqual(usage?.total ?? -1, 0.4, accuracy: 1e-6)
        let then = ["en0": LinkBytes(received: 5000, sent: 200)]
        let now = ["en0": LinkBytes(received: 7000, sent: 250), "en1": LinkBytes(received: 999999, sent: 1111)]
        let rate = NetworkRate(now: now,old: then,elapsed: 2)
        XCTAssertEqual(rate?.down, 1000)
        XCTAssertEqual(rate?.up, 25)
        XCTAssertNil(NetworkRate(now: then,old: now,elapsed: 2))
        XCTAssertNil(NetworkRate(now: now,old: then,elapsed: 50))
        XCTAssertNil(NetworkRate(now: now,old: then,elapsed: 0))
        XCTAssertEqual(NetworkRate.text(nil), "—")
        XCTAssertEqual(NetworkRate.text(0), "0 B/s")
        XCTAssertEqual(NetworkRate.text(1_500_000), "1.5 MB/s")
        XCTAssertNil(VolumeUse(100,0))
        XCTAssertNil(VolumeUse(101,100))
        XCTAssertEqual(VolumeUse(40,100)?.fraction,0.4)
    }

    func testMachineCounters() async throws {
        guard ProcessInfo.processInfo.environment["CHARGE80_TEST_HARDWARE"] == "1" else {
            throw XCTSkip("Optional local hardware test")
        }
        let reader = MachineReader()
        let first = await reader.read(reset:true)
        XCTAssertNil(first.cpu)
        XCTAssertNil(first.network)
        try await Task.sleep(for: .milliseconds(550))
        let s = await reader.read()
        let cpu = try XCTUnwrap(s.cpu)
        let disk = try XCTUnwrap(s.disk)
        let ram = try XCTUnwrap(s.ram)
        print(Product.chip, Product.system, "CPU",cpu.total, "RAM",ram.used,ram.total,"disk",disk.used,disk.total,
              "network",NetworkRate.text(s.network?.down),NetworkRate.text(s.network?.up),"cycles",s.battery?.cycles as Any)
        XCTAssertTrue((0...1).contains(cpu.total))
        XCTAssertGreaterThan(ram.used,0)
        XCTAssertGreaterThan(disk.used,0)
        for _ in 0..<5 {
            try await Task.sleep(for:.milliseconds(400))
            let next = await reader.read()
            let delta = try XCTUnwrap(next.cpu)
            XCTAssertTrue((0...1).contains(delta.total))
        }
        let wake = await reader.read(reset: true)
        XCTAssertNil(wake.cpu)
        XCTAssertNil(wake.network)
    }
}

extension DashboardTests {
    @MainActor
    func testHomeByDefaultAndIndependentPages() async {
        let nav = Navigation()
        XCTAssertEqual(nav.page,.home)
        XCTAssertEqual(AssistantPage.allCases.map(\.rawValue),["仪表盘","电池管理","菜单栏管理","设置"])
        let device = DeviceMonitor()
        let start = Date()
        func sample(_ offset:Double) -> MachineSample {
            MachineSample(time:start.addingTimeInterval(offset),cpu:nil,ram:nil,disk:nil,network:nil,battery:nil)
        }
        for i in 0...160 { device.append(sample(Double(i) * 2)) }
        XCTAssertEqual(device.samples.count,151)
        device.append(sample(-10))
        XCTAssertEqual(device.samples.count,1)
        for resource in Resource.allCases { XCTAssertNil(resource.fraction(device.current)) }
    }

    @MainActor
    func testWindowPreview() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["MAIBAN_RENDER_DIR"] else { throw XCTSkip("Optional read-only local render") }
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath:path)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let domain = "MaiBan-ui-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let demo = env["MAIBAN_PUBLIC_PREVIEW"] == "1"
        let layout: BarLayout
        if demo {
            // Three hidden items, a divider, the meter and cat, then four system items.
            let items = (1...10).map { i in
                BarItem(id:CGWindowID(i),pid:123,bundle:"test.app",owner:"Demo",key:"Item-0",
                        frame:CGRect(x:i * 40,y:0,width:40,height:26),onScreen:true)
            }
            layout = BarLayout(items:items,dividerID:4,badgeID:6,rightEdge:440)
        } else {
            layout = BarLayout.installedPreview() ?? BarLayout()
        }
        prefs.set(layout.divider != nil,forKey:"barEnabled")
        let bar = BarManager(defaults:prefs,initialLayout:layout)
        let model = ChargeModel(defaults:prefs)
        let device = DeviceMonitor()
        if demo {
            // Reproducible product previews without reading the user's apps, disk or sensors.
            model.status = try StatusTests().fixture(percent:80)
            let now = Date()
            device.append(MachineSample(time:now,cpu:CPUUsage(user:0.11,system:0.04),
                ram:VolumeUse(16e9,32e9),disk:VolumeUse(328e9,512e9),network:nil,battery:nil))
            for i in 0...72 {
                let t = Double(i)
                let load = 6 * exp(-pow((t - 35) / 9, 2)) + 2 * sin(t / 6)
                let points: [SensorGroup:Temperature] = [
                    .cpu: Temperature([51 + load + sin(t * 0.7)])!,
                    .gpu: Temperature([45 + load * 0.7 + cos(t * 0.35)])!,
                    .battery: Temperature([32 + t * 0.02])!
                ]
                model.history.append(ThermalSample(time:now.addingTimeInterval((t - 72) * 5),
                    temperatures:points,fans:[1320,1450],pressure:.nominal))
            }
        } else {
            let reader = MachineReader()
            let thermal = SensorMonitor()
            model.status = try JSONDecoder().decode(BatteryStatus.self,from:Backend.run(["status","--json"]))
            let n = Int(env["MAIBAN_RENDER_SAMPLES"] ?? "") ?? 18
            for i in 0..<n {
                if i > 0 { try await Task.sleep(for:.milliseconds(300)) }
                device.append(await reader.read())
                if i % 4 == 0 { model.history.append(await thermal.sample()) }
            }
        }
        func render<V: View>(_ name:String, _ content: V, _ expected:CGSize,
                             dark: Bool = false, solid: Bool = false) throws {
            let night = dark || model.theme.dark
            // Offscreen rendering has no desktop for AppKit to sample.
            let root = content.background(model.theme.palette.background)
                .environment(\.colorScheme,night ? .dark : .light)
                .environment(\.solidMaterials,solid)
            let view = NSHostingView(rootView:root)
            let size = view.fittingSize
            XCTAssertEqual(size,expected)
            let rect = CGRect(origin:.zero,size:size)
            let window = NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.appearance = NSAppearance(named:night ? .darkAqua : .aqua)
            window.contentView = view
            view.setFrameSize(size)
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:rect))
            view.cacheDisplay(in:rect,to:rep)
            let data = try XCTUnwrap(rep.representation(using:.png,properties:[:]))
            try data.write(to:folder.appendingPathComponent(name + ".png"))
            print("Rendered",name,size)
        }
        let apps = demo ? [] : await AppMemory.snapshot()
        for theme in Theme.allCases where theme == .liquid || env["MAIBAN_LIQUID_ONLY"] != "1" {
            model.theme = theme
            if demo {
                let view = MiniPanel(model:model,monitor:device,bar:bar,showPanel:{ _ in },tab:.tools,apps:[])
                try render("preview-" + theme.rawValue,view,ChargePanel.size)
                continue
            }
            let nav = Navigation()
            for page in AssistantPage.allCases {
                nav.page = page
                let name: String
                switch page {
                case .home: name = "dashboard"
                case .battery: name = "battery"
                case .menu: name = "layout"
                case .settings: name = "settings"
                }
                let view = AssistantWindow(model:model,navigation:nav,monitor:device,bar:bar)
                try render(name + "-" + theme.rawValue,view,AssistantWindow.size)
                if theme == .liquid {
                    try render(name + "-liquid-dark",view,AssistantWindow.size,dark:true)
                    if page == .home { try render(name + "-liquid-solid",view,AssistantWindow.size,solid:true) }
                }
            }
            for tab in MiniPanel.Tab.allCases {
                let label = tab == .overview ? "mini-" : "mini-tools-"
                let view = MiniPanel(model:model,monitor:device,bar:bar,showPanel:{ _ in },tab:tab,apps:apps)
                try render(label + theme.rawValue,view,ChargePanel.size)
                if theme == .liquid {
                    try render(label + "liquid-dark",view,ChargePanel.size,dark:true)
                    try render(label + "liquid-solid",view,ChargePanel.size,solid:true)
                }
            }
        }
    }
}
