import SwiftUI
import XCTest
@testable import Charge80

extension BarLayout {
    /// Read the installed copy only. The divider, rather than an optional
    /// icon, identifies the running manager in opt-in render tests.
    @MainActor static func installedPreview() -> BarLayout? {
        let info = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let own = info.compactMap {
            BarInventory.decode($0, display: CGDisplayBounds(CGMainDisplayID()), menuHeight: NSStatusBar.system.thickness)
        }.filter { $0.bundle == "local.charge80.app" }
        guard let divider = own.first(where: { $0.key == BarItem.separatorName }) else { return nil }
        let handle = own.first { $0.pid == divider.pid && $0.key == BarItem.handleName && $0.onScreen }
        let badge = own.first { $0.pid == divider.pid && $0.key == BarItem.badgeName && $0.onScreen }
        let mode: MenuControlMode = handle == nil ? (badge == nil ? .hidden : .cat) : (badge == nil ? .arrow : .both)
        return BarInventory.current(dividerID:divider.id,handleID:handle?.id,badgeID:badge?.id,controls:mode)
    }
}

@MainActor
private final class TestBinding: BarKeyBinding {
    var available = true
    var action: (() -> Void)?
    var installed: Bool { action != nil }
    func install(_ action: @escaping () -> Void) -> Bool {
        if available { self.action = action }
        return available
    }
    func remove() { action = nil }
}

final class ControlModeTests: XCTestCase {
    @MainActor
    func testMenuPositionSurvivesRemovalButNewCommandDragWins() async throws {
        let domain = "MenuControlTests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName:domain) }
        for name in [BarItem.badgeName, BarItem.handleName] {
            XCTAssertNil(BarManager.controlPosition(name,in:prefs))
            prefs.set(314,forKey:"lastControlPosition." + name)
            XCTAssertEqual(BarManager.controlPosition(name,in:prefs),314)
            prefs.set(218,forKey:BarManager.positionKey(name))
            XCTAssertEqual(BarManager.controlPosition(name,in:prefs),218)
        }
    }

    func testFourModesKeepMeterAndBoundary() {
        func entry(_ id: UInt32, _ key: String, _ x: CGFloat, visible: Bool = true) -> BarItem {
            BarItem(id:id,pid:getpid(),bundle:"local.charge80.app",owner:"麦伴",key:key,
                    frame:CGRect(x:x,y:0,width:32,height:37),onScreen:visible)
        }
        let items = [entry(1,"Item-0",101),entry(2,BarItem.separatorName,150),entry(3,"App",200),
                     entry(4,BarItem.handleName,250),entry(5,BarItem.badgeName,300),
                     entry(8,BarItem.badgeName,345,visible:false),entry(9,BarItem.handleName,385,visible:false),
                     BarItem(id:6,pid:101,bundle:"com.apple.controlcenter",owner:"Control Center",key:"BentoBox",
                             frame:CGRect(x:410,y:0,width:32,height:37),onScreen:true)]
        for (mode, expected) in [(MenuControlMode.cat,[UInt32(3),5,6]),(.arrow,[3,4,6]),(.both,[3,4,5,6]),(.hidden,[3,6])] {
            let layout = BarLayout(items:items,dividerID:2,handleID:mode.showsHandle ? 4 : nil,
                                   badgeID:mode.showsBadge ? 5 : nil,rightEdge:442,controls:mode)
            XCTAssertEqual(layout.visible.map(\.id),expected,mode.rawValue)
            XCTAssertEqual(layout.hidden.map(\.id),[1])
            XCTAssertTrue(layout.hidden[0].isCharge)
            XCTAssertTrue(layout.canCollapse)
            XCTAssertEqual(layout.shelfItems.map(\.id),[1])
            XCTAssertNotNil(layout.position(hiddenCount:2))
            XCTAssertNil(layout.position(hiddenCount:3))
            XCTAssertEqual(layout.placement(source:3,before:nil,inHidden:true)?.before,2)
            XCTAssertEqual(layout.placement(source:1,before:nil,inHidden:false)?.before,expected[1])
        }
    }

    func testMissingOrUnreachableControlsNeverMeanKeyboardMode() {
        let items = [1,2,3,4].map { n in
            BarItem(id:UInt32(n),pid:getpid(),bundle:"local.charge80.app",owner:"Test",key:"",
                    frame:CGRect(x:100*n,y:0,width:32,height:37),onScreen:n != 4)
        }
        XCTAssertFalse(BarLayout(items:items,dividerID:2).canCollapse)
        XCTAssertFalse(BarLayout(items:items,dividerID:2,badgeID:1,controls:.cat).canCollapse)
        XCTAssertFalse(BarLayout(items:items,dividerID:2,badgeID:4,controls:.cat).canCollapse)
        XCTAssertFalse(BarLayout(items:items,dividerID:2,badgeID:3,controls:.both).canCollapse)
        XCTAssertFalse(BarLayout(items:items,dividerID:2,handleID:3,controls:.both).canCollapse)
        XCTAssertFalse(BarLayout(items:items,controls:.hidden).canCollapse)
        XCTAssertTrue(BarLayout(items:items,dividerID:2,badgeID:3,controls:.cat).canCollapse)
    }

    @MainActor
    func testModesPersistAndRespectIndependentPreferences() async throws {
        let domain = "MenuControlTests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName:domain) }
        prefs.set("liquid", forKey:Theme.preferenceKey)
        prefs.set("电量和 CPU 温度",forKey:"menuMetric")
        prefs.set(742,forKey:BarManager.positionKey(BarItem.separatorName))
        XCTAssertEqual(MenuControlMode.saved(in:prefs), .cat)
        prefs.set("unknown", forKey:MenuControlMode.key)
        let key = TestBinding()
        let bar = BarManager(defaults:prefs,shortcut:key)
        XCTAssertEqual(bar.controlMode, .cat)
        for mode in MenuControlMode.allCases {
            bar.setControlMode(mode)
            let read = BarManager(defaults:prefs)
            XCTAssertEqual(read.controlMode,mode)
            XCTAssertEqual(key.installed,mode == .hidden)
        }
        bar.setHotkey(false)
        XCTAssertTrue(key.installed)
        bar.setControlMode(.cat)
        XCTAssertFalse(key.installed)
        XCTAssertNil(prefs.object(forKey:"barHotKey"))
        XCTAssertEqual(prefs.string(forKey:Theme.preferenceKey),"liquid")
        XCTAssertEqual(prefs.integer(forKey:BarManager.positionKey(BarItem.separatorName)),742)
        XCTAssertEqual(prefs.string(forKey:"menuMetric"),"电量和 CPU 温度")
    }

    @MainActor
    func testShortcutConflictPreservesButtonOnSwitchAndRestoresCatAtStartup() async throws {
        let domain = "MenuControlTests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName:domain) }
        let key = TestBinding()
        key.available = false
        let bar = BarManager(defaults:prefs,shortcut:key)
        bar.setControlMode(.arrow)
        bar.setControlMode(.hidden)
        XCTAssertEqual(bar.controlMode,.arrow)
        XCTAssertEqual(MenuControlMode.saved(in:prefs),.arrow)
        XCTAssertNotNil(bar.shortcutWarning)
        prefs.set("hidden",forKey:MenuControlMode.key)
        let launch = BarManager(defaults:prefs,shortcut:key)
        launch.restoreShortcut()
        XCTAssertEqual(launch.controlMode,.cat)
        XCTAssertEqual(MenuControlMode.saved(in:prefs),.cat)
        XCTAssertNotNil(launch.shortcutWarning)
    }

    @MainActor
    func testKeyboardModeBorrowsExistingShortcutWithoutLosingIt() async throws {
        let domain = "MenuControlTests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName:domain) }
        prefs.set(true,forKey:"barEnabled")
        prefs.set(true,forKey:"barHotKey")
        let key = TestBinding()
        let bar = BarManager(defaults:prefs,shortcut:key)
        bar.restoreShortcut()
        XCTAssertTrue(key.installed)
        key.available = false
        bar.setControlMode(.hidden)
        XCTAssertTrue(bar.keyboardOnly)
        bar.setHotkey(false)
        bar.setControlMode(.both)
        XCTAssertTrue(key.installed)
        XCTAssertTrue(prefs.bool(forKey:"barHotKey"))
        bar.setHotkey(false)
        XCTAssertFalse(key.installed)
    }

    @MainActor
    func testKeyboardOnlyPopoverWithoutAnyStatusButton() async throws {
        guard ProcessInfo.processInfo.environment["MAIBAN_MENU_CHECK"] == "1" else { throw XCTSkip() }
        _ = NSApplication.shared
        let domain = "MenuControlTests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName:domain) }
        let model = ChargeModel(defaults:prefs)
        let monitor = DeviceMonitor()
        let key = TestBinding()
        let bar = BarManager(defaults:prefs,shortcut:key)
        bar.setControlMode(.hidden)
        bar.quickMenu.content = { [unowned bar] in MiniPanel(model:model,monitor:monitor,bar:bar,showPanel:{_ in}) }
        defer { bar.quickMenu.close() }
        let fire = try XCTUnwrap(key.action)
        for _ in 0..<2 {
            fire()
            XCTAssertTrue(bar.quickMenu.isShown)
            let rect = try XCTUnwrap(bar.quickMenu.frame)
            XCTAssertTrue(NSScreen.screens.contains { $0.frame.contains(rect) })
            fire()
            XCTAssertFalse(bar.quickMenu.isShown)
            XCTAssertNil(bar.quickMenu.frame)
        }
    }
}
