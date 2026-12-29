import SwiftUI
import XCTest
@testable import Charge80

final class BarManagerTests: XCTestCase {
    func item(_ id: CGWindowID, _ x: CGFloat, width: CGFloat = 40, title: String = "Item-0",
              shown: Bool = true, system: Bool = false) -> BarItem {
        BarItem(id: id, pid: 123, bundle: system ? "com.apple.controlcenter" : "test.app",
                owner: "Test", key: title, frame: CGRect(x: x, y: 0, width: width, height: 37),
                onScreen: shown)
    }

    func sample(expanded: Bool = true, moved: Bool = false) -> BarLayout {
        let shift: CGFloat = expanded ? 0 : 4992
        let items = [item(7, 880, width: 120, title: "Clock", system: true),
                     item(1, 640 - shift, shown: expanded),
                     item(6, 840, title: "BentoBox", system: true),
                     item(3, (moved ? 720 : 680) - shift,width: 40 + shift, shown: expanded),
                     item(4, 760),item(5, 800),
                     item(2, moved ? 680 - shift : 720, shown: !moved || expanded)]
        return BarLayout(items: items, dividerID: 3, handleID: 5, rightEdge: 1000)
    }

    func testFoldedAndExpandedOrderAndDividerTargetAreEquivalent() {
        for expanded in [false, true] {
            let layout = sample(expanded: expanded)
            XCTAssertEqual(layout.visible.map(\.id), [2,4,5,6,7])
            XCTAssertEqual(layout.hidden.map(\.id), [1])
            XCTAssertEqual(layout.position(hiddenCount: 0), 323)
            XCTAssertEqual(layout.position(hiddenCount: 2), 243)
            XCTAssertNil(layout.position(hiddenCount: 4))
            XCTAssertNil(layout.position(hiddenCount: -1))
            XCTAssertTrue(layout.canCollapse)
            XCTAssertFalse(layout.visible.last!.movable)
            XCTAssertFalse(layout.handle!.movable)
        }
    }

    func testNeighborOffsetsWithAPreviouslyFoldedLayout() {
        let saved: [CGWindowID: Int] = [1: 5730, 2: 5650, 4: 199]
        for expanded in [true, false] {
            let layout = sample(expanded: expanded, moved: true)
            let position = layout.preferredPosition(hiddenCount: 1) { saved[$0.id] }
            XCTAssertEqual(position, 5690)
            XCTAssertEqual(layout.preferredPosition(hiddenCount: 2) { saved[$0.id] }, 243)
            XCTAssertEqual(layout.preferredPosition(hiddenCount: 1) { _ in nil }, 283)
        }
    }

    func testNotchDoesNotChangeMembership() {
        let items = [item(1, -4300, shown: false), item(2, -4260,width: 5000, shown: false),
                     item(3, 740, shown: false), item(4, 780)]
        let layout = BarLayout(items: items,dividerID: 2,handleID: 4,rightEdge: 1000)
        XCTAssertEqual(layout.hidden.map(\.id), [1])
        XCTAssertEqual(layout.visible.map(\.id), [3,4])
        XCTAssertTrue(layout.canCollapse)
    }

    func testUnreachableHandlePreventsFolding() {
        XCTAssertFalse(BarLayout().canCollapse)
        XCTAssertFalse(BarLayout(items: [item(1, 600),item(2, 700)], dividerID: 2,handleID: 1).canCollapse)
        XCTAssertFalse(BarLayout(items: [item(1, 600),item(2, 700,shown:false)], dividerID: 1,handleID: 2).canCollapse)
    }

    func testDragMustBeVerifiedAgainstNewSystemOrder() throws {
        let before = sample()
        let move = try XCTUnwrap(before.placement(source: 2, before: nil, inHidden: true))
        XCTAssertFalse(move.confirmed(in: before))
        XCTAssertTrue(move.confirmed(in: sample(moved: true)))
        XCTAssertTrue(move.confirmed(in: sample(expanded: false, moved: true)))
        let path = try XCTUnwrap(BarDrag.path(for: move, layout: before))
        XCTAssertTrue(path.allSatisfy { $0.y == 18.5 })
        XCTAssertNil(BarDrag.path(for: move, layout: sample(expanded: false)))
        for invalid: CGWindowID in [0,3,5,6,7,888] {
            XCTAssertNil(before.placement(source: invalid, before: 1, inHidden: true))
        }
        XCTAssertNil(before.placement(source: 1, before: 1, inHidden: true))
        XCTAssertNil(before.placement(source: 1, before: 4, inHidden: true))
        XCTAssertNil(before.placement(source: 2, before: 7, inHidden: false))
    }

    func testIgnoreNormalWindowsAndInactiveMenuDuplicates() {
        let bounds = CGRect(x:0,y:0,width:1440,height:900)
        func read(_ layer: Int, x: CGFloat, y: CGFloat) -> BarItem? {
            let fields: [String:Any] = [
                kCGWindowLayer as String: layer, kCGWindowOwnerPID as String: getpid(),
                kCGWindowNumber as String: CGWindowID(3),
                kCGWindowBounds as String: CGRect(x:x,y:y,width:34,height:37).dictionaryRepresentation
            ]
            return BarInventory.decode(fields, display: bounds, menuHeight: 37)
        }
        XCTAssertNil(read(0,x:500,y:0))
        XCTAssertNil(read(BarInventory.statusLayer,x:0,y:0))
        XCTAssertNil(read(BarInventory.statusLayer,x:100,y:120))
        XCTAssertNotNil(read(BarInventory.statusLayer,x:-4100,y:0))
        XCTAssertNotNil(read(BarInventory.statusLayer,x:940,y:0))
    }

    @MainActor
    func testPreferencesAreLocalAndIsolated() async throws {
        let domain = "Charge80-bar-tests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set("glass", forKey: Theme.preferenceKey)
        prefs.set(10000000, forKey: "barSeconds")
        let bar = BarManager(defaults: prefs)
        XCTAssertFalse(bar.enabled)
        XCTAssertEqual(bar.interval, 15)
        bar.interval = 30
        bar.shelfEnabled = false
        let another = BarManager(defaults: prefs)
        XCTAssertEqual(another.interval, 30)
        XCTAssertFalse(another.shelfEnabled)
        XCTAssertEqual(prefs.string(forKey: Theme.preferenceKey), "glass")
        XCTAssertNil(prefs.object(forKey: "menuMetric"))
    }

    @MainActor
    func testLegacyHoverPreferenceDoesNotEnablePointerEntry() async throws {
        let domain = "Charge80-click-tests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(true, forKey: "barEnabled")
        prefs.set(true, forKey: "barHover")
        for mode in MenuControlMode.allCases {
            prefs.set(mode.rawValue, forKey: MenuControlMode.key)
            let manager = BarManager(defaults: prefs, initialLayout: sample(expanded: false))
            XCTAssertFalse(manager.expanded)
            XCTAssertFalse(manager.responds(to: #selector(NSResponder.mouseEntered(with:))))
            XCTAssertTrue(manager.shelfEnabled)
            XCTAssertEqual(manager.interval, 15)
        }
    }

    // Optional read-only snapshot of the installed menu. Never add another
    // divider, request permissions, move an icon or use the charging controls.
    @MainActor
    func testLocalMenuPreview() async throws {
        guard let path = ProcessInfo.processInfo.environment["CHARGE80_BAR_RENDER_DIR"] else {
            throw XCTSkip("Set CHARGE80_BAR_RENDER_DIR to preview the installed layout")
        }
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder,withIntermediateDirectories: true)
        let domain = "Charge80-editor-tests-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(true, forKey: "barEnabled")
        let layout = try XCTUnwrap(BarLayout.installedPreview())
        prefs.set(layout.controls.rawValue, forKey: MenuControlMode.key)
        XCTAssertTrue(layout.canCollapse)
        print("Installed visible count",layout.visible.count,"hidden count",layout.hidden.count)
        let bar = BarManager(defaults: prefs, initialLayout: layout)
        let model = ChargeModel(defaults: prefs)
        model.status = try JSONDecoder().decode(BatteryStatus.self,from: Backend.run(["status","--json"]))
        model.history.append(await SensorMonitor().sample())
        for theme in Theme.allCases {
            model.theme = theme
            let view = NSHostingView(rootView: BarEditor(bar: bar,model: model))
            let size = view.fittingSize
            XCTAssertEqual(size.width, 760)
            XCTAssertLessThan(size.height, 600)
            let rect = CGRect(origin: .zero,size: size)
            let window = NSWindow(contentRect: rect,styleMask: [.borderless],backing: .buffered,defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: theme.dark ? .darkAqua : .aqua)
            window.contentView = view
            view.setFrameSize(size)
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
            view.cacheDisplay(in: rect,to: rep)
            let data = try XCTUnwrap(rep.representation(using:.png,properties:[:]))
            try data.write(to: folder.appendingPathComponent("menu-" + theme.rawValue + ".png"))
            window.close()
        }
    }
}

extension BarManagerTests {
    @MainActor
    func testBrandButtonUsesSystemTemplateAndSafeInitialPosition() async {
        XCTAssertEqual(MaiMark.statusImage.size, NSSize(width:22, height:22))
        XCTAssertTrue(MaiMark.statusImage.isTemplate)
        XCTAssertTrue(MaiMark.image.isTemplate)
        XCTAssertNotNil(MaiMark.statusImage.accessibilityDescription)
        XCTAssertEqual(BarManager.badgePosition(arrow:193,divider:632),185)
        XCTAssertEqual(BarManager.badgePosition(arrow:nil,divider:nil),185)
        XCTAssertLessThan(BarManager.badgePosition(arrow:221,divider:142),142)
        XCTAssertLessThan(BarManager.badgePosition(arrow:6102,divider:5200),193)
    }

    func testFoldingDoesNotHideAnAppEntryOrConfuseItWithReadings() throws {
        func make(_ x:CGFloat, onScreen:Bool = true) -> BarLayout {
            var items = sample().all + [sample().divider!]
            items.append(BarItem(id:71,pid:getpid(),bundle:"local.charge80.app",owner:"麦伴",
                                 key:"Item-0",frame:CGRect(x:550,y:0,width:83,height:37),onScreen:true))
            items.append(BarItem(id:72,pid:getpid(),bundle:"local.charge80.app",owner:"麦伴",
                                 key:BarItem.badgeName,frame:CGRect(x:x,y:0,width:38,height:37),onScreen:onScreen))
            return BarLayout(items:items,dividerID:3,handleID:5,rightEdge:1000)
        }
        let layout = make(775)
        let badge = try XCTUnwrap(layout.badge)
        XCTAssertEqual(badge.id,72)
        XCTAssertFalse(badge.isCharge)
        XCTAssertFalse(badge.movable)
        XCTAssertEqual(layout.hidden.first?.isCharge,true)
        XCTAssertTrue(layout.canCollapse)
        XCTAssertNil(layout.placement(source:72,before:nil,inHidden:true))
        XCTAssertFalse(make(601).canCollapse)
        XCTAssertFalse(make(775,onScreen:false).canCollapse)
        let index = try XCTUnwrap(layout.all.firstIndex(where: { $0.isBadge }))
        XCTAssertNotNil(layout.position(hiddenCount:index))
        XCTAssertNil(layout.position(hiddenCount:index+1))
        let anonymous = BarLayout(items:[item(1,460,title:""),item(2,520,title:""),item(3,570,title:"")],
                                  dividerID:1,handleID:2,badgeID:3,rightEdge:900)
        XCTAssertTrue(anonymous.badge?.isBadge == true)
        XCTAssertTrue(anonymous.canCollapse)
    }
}

extension BarManagerTests {
    func testOldButtonsAreNotReportedAsExtraBatteryMeters() {
        func appItem(_ id: CGWindowID, _ name: String, _ visible: Bool, _ x: CGFloat) -> BarItem {
            BarItem(id:id,pid:getpid(),bundle:"local.charge80.app",owner:"麦伴",key:name,
                    frame:CGRect(x:x,y:0,width:33,height:37),onScreen:visible)
        }
        let items = [appItem(10,BarItem.handleName,false,600),appItem(11,BarItem.handleName,true,600),
                     appItem(12,BarItem.separatorName,false,300),appItem(13,BarItem.separatorName,true,300),
                     appItem(14,BarItem.badgeName,true,635),appItem(15,"Item-0",false,-4100)]
        let layout = BarLayout(items:items,dividerID:13,handleID:11,badgeID:14,rightEdge:900)
        XCTAssertEqual(layout.visible.map(\.id),[11,14])
        XCTAssertEqual(layout.hidden.map(\.id),[15])
        XCTAssertEqual(layout.all.filter(\.isCharge).map(\.id),[15])
        XCTAssertTrue(layout.canCollapse)
    }
}

extension BarManagerTests {
    func testStatusButtonInsertionAndControlCenterPositionRefresh() {
        let badge = item(5,1499,width:38,title:BarItem.badgeName)
        let systemItems = [item(1,1348,width:38,title:"",system:true),item(2,1386,width:38,title:"",system:true),
                           item(3,1424,width:42,title:"",system:true),item(4,1537,width:34,title:"",system:true)]
        let old: [CGFloat] = [306,268,226,159]
        let current: [CGFloat] = [344,306,264,159]
        XCTAssertEqual(BarInventory.badgeOffset(items:systemItems,badge:badge,rightEdge:1728,positions:old),38)
        XCTAssertEqual(BarInventory.badgeOffset(items:systemItems,badge:badge,rightEdge:1728,positions:current),0)
        XCTAssertEqual(BarInventory.badgeOffset(items:systemItems,badge:nil,rightEdge:1728,positions:old),0)
        XCTAssertEqual(BarInventory.badgeOffset(items:[systemItems[0]],badge:badge,rightEdge:1728,positions:old),0)
    }
}

extension BarManagerTests {
    @MainActor
    func testTransparentStatusOutlineAtBothScales() async throws {
        for scale in [1,2] {
            let side = Int(MaiMark.statusSide) * scale
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:side,pixelsHigh:side,
                bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
                colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0))
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep:bitmap))
            NSGraphicsContext.current = context
            context.cgContext.clear(CGRect(x:0,y:0,width:side,height:side))
            MaiMark.statusImage.draw(in:CGRect(x:0,y:0,width:side,height:side))
            var coverage = 0.0
            for y in 0..<side {
                for x in 0..<side {
                    let c = try XCTUnwrap(bitmap.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB))
                    coverage += c.alphaComponent
                    if c.alphaComponent > 0.05 {
                        XCTAssertEqual(c.redComponent,c.greenComponent,accuracy:0.01)
                        XCTAssertEqual(c.greenComponent,c.blueComponent,accuracy:0.01)
                    }
                    if (x == side/2 && y == side/2) || (x == 0 || y == 0 || x == side-1 || y == side-1) {
                        XCTAssertLessThan(c.alphaComponent,0.03)
                    }
                }
            }
            let fraction = coverage / Double(side*side)
            XCTAssertTrue((0.15...0.32).contains(fraction))
            print("Menu template",side,"px, ink coverage",fraction)
        }
    }
}

extension BarManagerTests {
    /// Explicit opt-in. Exercise the same in-memory item reader as the editor.
    /// Only report counts, never export pixels or request permissions.
    @MainActor
    func testOptInLocalStatusWindows() async throws {
        guard ProcessInfo.processInfo.environment["MAIBAN_STATUS_CHECK"] == "1",
              CGPreflightScreenCaptureAccess() else { throw XCTSkip("Requires explicit opt-in and existing access") }
        let layout = BarInventory.current(dividerID:nil,handleID:nil)
        let art = BarArtwork()
        art.refresh(layout.all)
        for _ in 0..<80 where !art.sampled { try await Task.sleep(for:.milliseconds(100)) }
        let missing = layout.all.filter { art.thumbnail(for:$0) == nil }
        print("Status windows read",art.thumbnails.count,"of",layout.all.count,"light ink",art.usesDarkStrip,
              "unavailable",missing.map(\.label))
        XCTAssertFalse(art.thumbnails.isEmpty)
        for entry in layout.all where entry.bundle == "com.anysphere.sand" || entry.bundle == "com.tencent.LemonMonitor" {
            XCTAssertNotNil(art.thumbnail(for:entry))
            XCTAssertGreaterThan(entry.frame.width,40)
        }
        art.stop()
        XCTAssertTrue(art.thumbnails.isEmpty)
    }
}

extension BarManagerTests {
    func testFullWidthItemsWrapWithoutClippingOrLosingOrder() throws {
        let widths: [CGFloat] = [38,38,33,35,38,83,94,38,52,32,33,38,95,38,38,42,33,38,34,159]
        var left:CGFloat = 701
        let icons = widths.enumerated().map { n,w in
            defer { left += w }
            return item(CGWindowID(n+1),left,width:w,shown:n >= 7)
        }
        let result = BarStrip.rows(icons)
        XCTAssertEqual(result.count,2)
        XCTAssertEqual(result.flatMap { $0 },icons)
        XCTAssertEqual(result.first?.count,7)
        XCTAssertEqual(result.last?.count,13)
        XCTAssertTrue(result.allSatisfy { $0.map(BarStrip.width).reduce(0,+) <= BarStrip.editorWidth-16 })
        XCTAssertGreaterThanOrEqual(BarStrip.width(icons[8]),51)
        XCTAssertGreaterThanOrEqual(BarStrip.width(icons[12]),94)
        XCTAssertGreaterThanOrEqual(BarStrip.width(icons.last!),158)
        XCTAssertTrue(BarStrip.rows([])[0].isEmpty)
        var long = [BarItem]()
        for n in 0...59 {
            let w:CGFloat = n == 0 ? 740 : 90
            long.append(item(CGWindowID(n+1),CGFloat(100*n),width:w))
        }
        XCTAssertEqual(BarStrip.rows(long).flatMap { $0 },long)
        XCTAssertTrue(BarStrip.rows(long).allSatisfy { $0.map(BarStrip.width).reduce(0,+) <= BarStrip.editorWidth-16 })
    }

    func testRowsHalfButtonInsertionAndFixedTail() throws {
        let list = sample().visible
        let frames:[String:CGRect] = [
            "show":CGRect(x:0,y:0,width:240,height:100),
            "hide":CGRect(x:0,y:150,width:240,height:60),
            "2":CGRect(x:140,y:4,width:40,height:40),
            "4":CGRect(x:180,y:4,width:40,height:40),
            "5":CGRect(x:100,y:52,width:40,height:40),
            "6":CGRect(x:140,y:52,width:40,height:40),
            "7":CGRect(x:180,y:52,width:40,height:40)
        ]
        func locate(_ x:CGFloat,_ y:CGFloat) -> BarStrip.Insertion? {
            BarStrip.insertion(at:CGPoint(x:x,y:y),hidden:false,items:list,frames:frames)
        }
        XCTAssertEqual(locate(141,20)?.before,2)
        XCTAssertEqual(locate(168,20)?.before,4)
        XCTAssertEqual(locate(230,20)?.before,5)
        XCTAssertEqual(locate(230,20)?.marker,CGPoint(x:220,y:24))
        XCTAssertEqual(locate(100,70)?.before,5)
        XCTAssertEqual(locate(234,70)?.before,5)
        XCTAssertNil(locate(10,145))
        let blank = try XCTUnwrap(BarStrip.insertion(at:CGPoint(x:10,y:160),hidden:true,items:[],frames:frames))
        XCTAssertTrue(blank.hidden)
        XCTAssertNil(blank.before)
    }

    func testNotchMoveHasWindowEndpointsButNeverUsesPhysicalMousePath() throws {
        let items = [item(1,600,shown:false),item(2,640,shown:false),item(3,680,shown:false),
                     item(4,720),item(5,760),item(6,800,width:120,title:"Clock",system:true)]
        let layout = BarLayout(items:items,dividerID:2,handleID:5,rightEdge:920)
        XCTAssertEqual(layout.leadingOverflow.map(\.id),[3])
        XCTAssertEqual(layout.shelfItems.map(\.id),[1,3])
        for (source,target,hidden) in [(4,1,true),(3,1,true),(1,4,false),(3,5,false)] {
            let move = try XCTUnwrap(layout.placement(source:CGWindowID(source),before:CGWindowID(target),inHidden:hidden))
            XCTAssertNil(BarDrag.path(for:move,layout:layout))
            let pair = try XCTUnwrap(BarDrag.endpoints(for:move,layout:layout))
            XCTAssertEqual(pair.source.id,CGWindowID(source))
            XCTAssertEqual(pair.target.id,CGWindowID(target))
        }
        for move in [BarMove(source:3,before:6,toHidden:false),BarMove(source:3,before:1,toHidden:false),
                     BarMove(source:5,before:4,toHidden:false),BarMove(source:4,before:42,toHidden:true)] {
            XCTAssertNil(BarDrag.endpoints(for:move,layout:layout))
        }
    }

    func testThumbnailRejectsDividersTransparentPixelsAndReusedIDs() throws {
        let app = item(22,-4400,shown:false)
        XCTAssertTrue(BarThumbnail.allowed(app))
        XCTAssertFalse(BarThumbnail.allowed(item(24,610,width:5000)))
        XCTAssertFalse(BarThumbnail.allowed(item(25,640,width:24,title:BarItem.separatorName)))
        XCTAssertFalse(BarThumbnail.allowed(item(26,750,title:"AudioVideoModule",system:true)))
        XCTAssertFalse(BarThumbnail.allowed(item(27,710,width:751)))
        let ctx = try XCTUnwrap(CGContext(data:nil,width:80,height:74,bitsPerComponent:8,bytesPerRow:0,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        XCTAssertNil(BarThumbnail(item:app,image:try XCTUnwrap(ctx.makeImage())))
        ctx.setFillColor(CGColor(gray:1,alpha:1))
        ctx.fill(CGRect(x:15,y:4,width:12,height:22))
        let t = try XCTUnwrap(BarThumbnail(item:app,image:try XCTUnwrap(ctx.makeImage())))
        XCTAssertEqual(t.lightInk,true)
        XCTAssertTrue(t.matches(item(22,850)))
        XCTAssertFalse(t.matches(item(23,850)))
        XCTAssertFalse(t.matches(item(22,850,width:35)))
        XCTAssertFalse(t.matches(BarItem(id:22,pid:321,bundle:app.bundle,owner:"Other",key:app.key,
                                         frame:app.frame,onScreen:false)))
        ctx.setFillColor(CGColor(gray:0,alpha:1))
        ctx.fill(CGRect(x:15,y:4,width:12,height:22))
        XCTAssertEqual(BarThumbnail(item:app,image:try XCTUnwrap(ctx.makeImage()))?.lightInk,false)
    }
}

extension BarManagerTests {
    func testPopoverFollowsUsableScreenEdgesAfterResizing() {
        let screen = CGRect(x:71,y:0,width:1657,height:1079)
        var frame = CGRect(x:1309,y:30,width:471,height:131)
        XCTAssertEqual(BarStrip.shelfX(frame,inside:screen),1249)
        frame.origin.x = 200
        XCTAssertEqual(BarStrip.shelfX(frame,inside:screen),200)
        frame.origin.x = 20
        XCTAssertEqual(BarStrip.shelfX(frame,inside:screen),79)
        let other = screen.offsetBy(dx:-1728,dy:50)
        XCTAssertEqual(BarStrip.shelfX(frame,inside:other),-479)
    }
}
