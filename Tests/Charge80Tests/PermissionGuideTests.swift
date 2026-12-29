import AppKit
import SwiftUI
import XCTest
@testable import Charge80

final class PermissionGuideTests: XCTestCase {
    func testGuideFollowsBottomOfScreenAboveDock() {
        for screen in [CGRect(x:71,y:0,width:1657,height:1079),
                       CGRect(x:-1500,y:80,width:1500,height:770),
                       CGRect(x:0,y:-820,width:1330,height:760)] {
            let frame = PermissionGuide.frame(in:screen)
            XCTAssertTrue(screen.contains(frame))
            XCTAssertEqual(frame.minY-screen.minY,22,accuracy:0.1)
            XCTAssertEqual(frame.midX,screen.midX,accuracy:0.51)
        }
    }

    func testGuideDeepLinksAndTargetIdentity() {
        XCTAssertEqual(MenuPermission.accessibility.url.absoluteString,"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        XCTAssertEqual(MenuPermission.screen.url.absoluteString,"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        XCTAssertNil(PermissionApp(bundle:Bundle(for:PermissionGuideTests.self)))
    }

    @MainActor
    func testDragDoesNotMoveOrDeleteInstalledApp() async {
        let operations = PermissionDragTile.allowedOperations(outside:true)
        XCTAssertTrue(operations.contains(.copy))
        XCTAssertTrue(operations.contains(.link))
        XCTAssertTrue(operations.intersection([.move,.delete]).isEmpty)
        XCTAssertTrue(PermissionDragTile.allowedOperations(outside:false).isEmpty)
    }

    @MainActor
    func testInstalledAppDragRepresentation() async throws {
        guard let bundle = Bundle(url:URL(fileURLWithPath:"/Applications/Charge80.app")) else {
            throw XCTSkip("Requires local installation of MaiBan")
        }
        let app = try XCTUnwrap(PermissionApp(bundle:bundle))
        XCTAssertEqual(app.name,"麦伴")
        let tile = PermissionDragTile(app,onDragging:{_ in },onDrop:{_ in })
        XCTAssertTrue(tile.acceptsFirstMouse(for:nil))
        XCTAssertFalse(tile.mouseDownCanMoveWindow)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        XCTAssertTrue(board.writeObjects([app.writer]))
        XCTAssertTrue(board.types?.contains(.fileURL) == true)
        let urls = try XCTUnwrap(board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL])
        XCTAssertEqual(urls.count,1)
        XCTAssertEqual(urls.first?.path,"/Applications/Charge80.app")
        XCTAssertEqual(urls.first.flatMap { Bundle(url:$0)?.bundleIdentifier },"local.charge80.app")
        XCTAssertEqual(urls.first?.pathExtension,"app")
    }

    @MainActor
    func testGuideRendering() async throws {
        guard let dir = ProcessInfo.processInfo.environment["MAIBAN_GUIDE_RENDER_DIR"] else {
            throw XCTSkip("Set MAIBAN_GUIDE_RENDER_DIR for local previews")
        }
        _ = NSApplication.shared
        let url = URL(fileURLWithPath:"/Applications/Charge80.app")
        let app = try XCTUnwrap(PermissionApp(bundle:try XCTUnwrap(Bundle(url:url))))
        let folder = URL(fileURLWithPath:dir)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        for p in MenuPermission.allCases {
            for dark in [false,true] {
                let card = PermissionCard(app:app,permission:p,openSettings:{},close:{},onDragging:{ _ in })
                    .environment(\.colorScheme,dark ? .dark : .light)
                let view = NSHostingView(rootView:card)
                XCTAssertEqual(view.fittingSize,PermissionGuide.size)
                let rect = NSRect(origin:.zero,size:PermissionGuide.size)
                let panel = NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],
                                    backing:.buffered,defer:false)
                panel.isReleasedWhenClosed = false
                defer { panel.close() }
                panel.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
                panel.isOpaque = false
                panel.backgroundColor = .clear
                panel.contentView = view
                view.setFrameSize(rect.size)
                view.layoutSubtreeIfNeeded()
                panel.displayIfNeeded()
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:rect))
                view.cacheDisplay(in:rect,to:rep)
                let data = try XCTUnwrap(rep.representation(using:.png,properties:[:]))
                let name = "guide-\(p == .screen ? "screen" : "accessibility")-\(dark ? "dark" : "light").png"
                try data.write(to:folder.appendingPathComponent(name))
            }
        }
    }
}
