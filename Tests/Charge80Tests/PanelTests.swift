import SwiftUI
import XCTest
@testable import Charge80

final class PanelTests: XCTestCase {
    func testMenuNeverReportsMissingDataAsZero() {
        let empty = ThermalSample(time: Date(), temperatures: [:], fans: nil, pressure: .fair)
        XCTAssertEqual(MenuMetric.cpu.title(percent: 90, sample: empty), "90% · —°")
        XCTAssertEqual(MenuMetric.none.title(percent: nil, sample: nil), "—%")
        let sample = ThermalSample(time: Date(), temperatures: [.battery: Temperature([20, 22])!],
                                   fans: [], pressure: .nominal)
        XCTAssertEqual(MenuMetric.battery.title(percent: 0, sample: sample), "0% · 21°")
        XCTAssertEqual(MenuMetric.gpu.title(percent: 0, sample: sample), "0% · —°")
    }

    @MainActor
    func testFiveThemesUseGlassByDefaultAndRememberSelection() async throws {
        let domain = "Charge80-tests-\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        XCTAssertEqual(Theme.allCases.map(\.rawValue), ["pearl", "carbon", "glass", "forest", "liquid"])
        XCTAssertEqual(ChargeModel(defaults: prefs).theme, .glass)
        prefs.set("removed-theme", forKey: Theme.preferenceKey)
        XCTAssertEqual(ChargeModel(defaults: prefs).theme, .glass)
        prefs.set(MenuMetric.gpu.rawValue, forKey: "menuMetric")
        let model = ChargeModel(defaults: prefs)
        model.status = try StatusTests().fixture()
        model.history.append(ThermalSample(time: Date(), temperatures: [.cpu: Temperature([44])!],
                                           fans: [0, 1200], pressure: .nominal))
        let originalTime = model.latest?.time
        for theme in Theme.allCases {
            model.theme = theme
            XCTAssertEqual(ChargeModel(defaults: prefs).theme, theme)
            XCTAssertEqual(prefs.string(forKey: "menuMetric"), MenuMetric.gpu.rawValue)
            XCTAssertEqual(model.status?.configuration.upperLimitPercent, 80)
            XCTAssertEqual(model.latest?.time, originalTime)
            XCTAssertFalse(model.busy)
        }
    }

    /// Offscreen rendering of the shipping SwiftUI view, without opening a second menu bar app.
    @MainActor
    func testLocalPanel() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let directory = env["CHARGE80_RENDER_DIR"] else {
            throw XCTSkip("Set CHARGE80_RENDER_DIR to render a live local preview")
        }
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: directory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let monitor = SensorMonitor()
        let domain = "Charge80-render-\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = ChargeModel(defaults: prefs)
        model.status = try JSONDecoder().decode(BatteryStatus.self, from: Backend.run(["status", "--json"]))
        let samples = Int(env["CHARGE80_RENDER_SAMPLES"] ?? "") ?? 4
        for i in 0..<samples {
            if i > 0 { try await Task.sleep(for: .seconds(5)) }
            model.history.append(await monitor.sample())
        }
        func render(_ name: String, theme: Theme) throws {
            model.theme = theme
            let dark = theme.dark
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = NSHostingView(rootView: ChargePanel(model: model, kind: .window)
                .environment(\.colorScheme, dark ? .dark : .light))
            let size = view.fittingSize
            let rect = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = appearance
            window.contentView = view
            view.setFrameSize(size)
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
            view.cacheDisplay(in: rect, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: folder.appendingPathComponent(name + ".png"))
            print(name, size, data.count)
            XCTAssertEqual(size, ChargePanel.size)
            XCTAssertLessThan(size.height, 680)
            window.close()
        }
        for theme in Theme.allCases { try render(theme.rawValue, theme: theme) }
        model.status = nil
        model.error = "限充后台不可用"
        model.fallbackPercent = SystemBattery.percent()
        model.history = ThermalHistory()
        model.history.append(ThermalSample(time: Date(), temperatures: [:], fans: nil, pressure: .fair))
        for theme in Theme.allCases { try render("no-readings-" + theme.rawValue, theme: theme) }
    }
}
