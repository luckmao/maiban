import SwiftUI
import XCTest
@testable import Charge80

final class QuickMenuTests: XCTestCase {
    @MainActor
    func testFreshMenuDefaultsToToolsInEveryTheme() async throws {
        _ = NSApplication.shared
        let suite = "QuickMenuTests.\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { prefs.removePersistentDomain(forName:suite) }
        let model = ChargeModel(defaults:prefs)
        let monitor = DeviceMonitor()
        let bar = BarManager(defaults:prefs)
        for theme in Theme.allCases {
            model.theme = theme
            let panel = MiniPanel(model:model,monitor:monitor,bar:bar,showPanel:{ _ in })
            XCTAssertEqual(panel.tab, .tools, theme.rawValue)
        }
    }

    func testGroupOnlyHelpersOfRunningApplications() {
        let editor = "/Applications/My Editor.app"
        let helper = editor + "/Contents/Frameworks/My Editor Helper.app"
        let child = helper + "/Contents/MacOS/My Editor Helper"
        XCTAssertEqual(AppMemory.owner(of:editor+"/Contents/MacOS/main",among:[editor]),editor)
        XCTAssertEqual(AppMemory.owner(of:child,among:[editor]),editor)
        XCTAssertEqual(AppMemory.owner(of:child,among:[editor,helper]),helper)
        XCTAssertNil(AppMemory.owner(of:"/usr/bin/yes",among:[editor]))
        XCTAssertNil(AppMemory.owner(of:"/Applications/My Editor.app.old/Contents/MacOS/Test",among:[editor]))
        XCTAssertNil(AppMemory.owner(of:child,among:[]))
        XCTAssertEqual(AppMemory.formatted(1_610_612_736),"1.50 GB")
        XCTAssertEqual(AppMemory.formatted(128*1024*1024),"128 MB")
    }

    @MainActor
    func testLiveAppsSortedAndCountedOnce() async throws {
        guard ProcessInfo.processInfo.environment["CHARGE80_TEST_HARDWARE"] == "1" else { throw XCTSkip() }
        let results = await AppMemory.snapshot()
        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results.map(\.bytes),results.map(\.bytes).sorted(by:>))
        XCTAssertEqual(Set(results.map(\.id)).count,results.count)
        XCTAssertTrue(results.allSatisfy { $0.bytes > 0 && $0.processes > 0 })
        print("Memory snapshot:",results.count,"apps,",results.reduce(0) { $0+$1.processes },"processes")
    }

    @MainActor
    func testStatusRatesUseTemplateAndStableWidth() async throws {
        _ = NSApplication.shared
        let empty = StatusMeter.activityImage(nil)
        let rate = NetworkRate(now:["en0":LinkBytes(received:4_000_000_000,sent:999_900)],
                               old:["en0":LinkBytes(received:0,sent:0)],elapsed:1)
        let sample = MachineSample(time:Date(),cpu:CPUUsage(user:0.92,system:0.08),ram:nil,disk:nil,network:rate,battery:nil)
        let full = StatusMeter.activityImage(sample)
        XCTAssertEqual(empty.size,full.size)
        XCTAssertTrue(full.isTemplate)
        XCTAssertTrue(full.accessibilityDescription?.contains("100%") == true)
        XCTAssertTrue(full.accessibilityDescription?.contains("4.0 GB/s") == true)
        XCTAssertTrue(empty.accessibilityDescription?.contains("—") == true)
        if let dir = ProcessInfo.processInfo.environment["MAIBAN_RENDER_DIR"] {
            let size = CGSize(width:full.size.width*6,height:full.size.height*6)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width),
                               pixelsHigh:Int(size.height),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,
                               isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
            NSColor.white.setFill()
            let rect = NSRect(origin:.zero,size:size)
            rect.fill()
            full.draw(in:rect)
            NSGraphicsContext.restoreGraphicsState()
            let data = try XCTUnwrap(bitmap.representation(using:.png,properties:[:]))
            try data.write(to:URL(fileURLWithPath:dir).appendingPathComponent("status-rates.png"))
        }
    }

    @MainActor
    func testPopoverPositionToggleAndRelease() async throws {
        guard ProcessInfo.processInfo.environment["MAIBAN_MENU_CHECK"] == "1" else { throw XCTSkip() }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let origin = NSPoint(x:screen.frame.midX+250,y:screen.visibleFrame.maxY-48)
        let owner = NSWindow(contentRect:NSRect(origin:origin,size:NSSize(width:92,height:26)),
                             styleMask:.borderless,backing:.buffered,defer:false)
        owner.isReleasedWhenClosed = false
        owner.backgroundColor = .clear
        owner.hasShadow = false
        let first = NSView(frame:NSRect(x:0,y:0,width:22,height:26))
        let second = NSView(frame:NSRect(x:70,y:0,width:22,height:26))
        owner.contentView?.addSubview(first)
        owner.contentView?.addSubview(second)
        owner.orderFront(nil)
        defer { owner.close() }
        let quick = QuickMenu()
        defer { quick.close() }
        let model = ChargeModel()
        let monitor = DeviceMonitor()
        let bar = BarManager()
        quick.content = { MiniPanel(model:model,monitor:monitor,bar:bar,showPanel:{_ in}) }
        var events = [Bool]()
        quick.visibility = { events.append($0) }
        quick.present(at:first)
        XCTAssertTrue(quick.isShown)
        let rect = try XCTUnwrap(quick.frame)
        XCTAssertEqual(rect.midX,origin.x + first.frame.midX,accuracy:3)
        XCTAssertLessThanOrEqual(rect.maxY,origin.y + 6)
        XCTAssertGreaterThanOrEqual(rect.maxY,origin.y - 15)
        quick.present(at:first, toggle:false)
        XCTAssertEqual(events,[true])
        quick.present(at:second)
        XCTAssertTrue(quick.isShown)
        XCTAssertEqual(try XCTUnwrap(quick.frame).midX,origin.x + second.frame.midX,accuracy:3)
        quick.present(at:second)
        XCTAssertFalse(quick.isShown)
        XCTAssertNil(quick.frame)
        XCTAssertEqual(events,[true,false,true,false])
        quick.present(at:first)
        NotificationCenter.default.post(name:NSApplication.didResignActiveNotification,object:NSApp)
        XCTAssertFalse(quick.isShown)
        XCTAssertNil(quick.frame)
        XCTAssertEqual(events,[true,false,true,false,true,false])
    }
}
