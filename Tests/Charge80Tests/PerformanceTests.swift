import AppKit
import SwiftUI
import XCTest
@testable import Charge80

final class PerformanceTests: XCTestCase {
    func testSamplingFollowsTheVisibleContent() {
        for window: AssistantPage? in [nil, .settings, .menu] {
            let hidden = MonitorDemand(window: window)
            XCTAssertFalse(hidden.live)
            XCTAssertTrue(hidden.readings(rates: false).isEmpty)
            XCTAssertEqual(hidden.readings(rates: true), [.activity])
            let popover = MonitorDemand(menu: true, window: window)
            XCTAssertTrue(popover.live)
            XCTAssertEqual(popover.readings(rates: false), [.activity, .disk])
        }
        XCTAssertEqual(MonitorDemand(window: .battery).readings(rates: false), [.battery])
        XCTAssertEqual(MonitorDemand(window: .home).readings(rates: true), [.activity, .disk])
        XCTAssertEqual(MonitorDemand(menu: true, window: .battery).readings(rates: false), .all)
    }

    @MainActor
    func testRateMeterContinuesAfterDismissAndStopsWhenDisabled() async throws {
        let monitor = DeviceMonitor()
        monitor.observe(MonitorDemand(window: .home))
        monitor.displayRates(true)
        monitor.observe(MonitorDemand(window: .battery))
        XCTAssertEqual(monitor.readings, [.activity, .battery])
        monitor.observe(MonitorDemand())
        XCTAssertEqual(monitor.readings, [.activity])
        monitor.displayRates(false)
        monitor.restart()
        monitor.refresh()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(monitor.readings.isEmpty)
        XCTAssertTrue(monitor.samples.isEmpty, "Discard delayed results of cancelled tasks")
    }

    @MainActor
    func testChartsOnlyInvalidateWhenInputsChange() async {
        _ = NSApplication.shared
        let plot = PlotCanvas<Int>.Surface(frame: CGRect(x: 0, y: 0, width: 96, height: 72))
        let window = NSWindow(contentRect: plot.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = plot
        window.displayIfNeeded()
        var drawn: [Int] = []
        func flush() {
            plot.displayIfNeeded()
            plot.layer?.displayIfNeeded()
        }
        func update(_ input: Int) {
            plot.update(PlotCanvas(input) { _, _ in drawn.append(input) })
            flush()
        }
        update(1)
        update(1)
        XCTAssertEqual(drawn, [1])
        update(2)
        XCTAssertEqual(drawn, [1, 2])
        XCTAssertTrue(plot.isFlipped)
        XCTAssertNil(plot.hitTest(.init(x: 10, y: 10)))
        plot.viewDidChangeEffectiveAppearance()
        flush()
        XCTAssertEqual(drawn, [1, 2, 2])
    }

    func testDemandSpecificLocalSensors() async throws {
        guard ProcessInfo.processInfo.environment["CHARGE80_TEST_HARDWARE"] == "1" else { throw XCTSkip() }
        let reader = MachineReader()
        let battery = await reader.read(readings: [.battery])
        XCTAssertNotNil(battery.battery)
        XCTAssertNil(battery.ram)
        XCTAssertNil(battery.disk)
        let resources = await reader.read(reset: true, readings: [.activity, .disk])
        XCTAssertNotNil(resources.disk)
        XCTAssertNotNil(resources.ram)
        XCTAssertNil(resources.battery)
        try await Task.sleep(for: .milliseconds(450))
        let rates = await reader.read(readings: [.activity])
        XCTAssertNotNil(rates.cpu)
        XCTAssertNil(rates.battery)
        XCTAssertNil(rates.disk)
        let percent = try XCTUnwrap(SystemBattery.percent())
        let status = try JSONDecoder().decode(BatteryStatus.self, from: Backend.run(["status", "--json"]))
        XCTAssertEqual(percent, status.battery.currentChargePercent, accuracy: 1)
        print("Power source and daemon", percent, status.battery.currentChargePercent)
    }
}
