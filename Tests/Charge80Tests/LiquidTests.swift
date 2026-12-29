import SwiftUI
import XCTest
@testable import Charge80

final class LiquidTests: XCTestCase {
    @MainActor
    func testSwitchingBackRestoresWindowMaterialAndAppearance() async throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect:CGRect(origin:.zero,size:AssistantWindow.size),
                              styleMask:[.titled,.fullSizeContentView],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for other in Theme.allCases where other != .liquid {
            Theme.liquid.apply(to:window)
            XCTAssertNil(window.appearance)
            XCTAssertFalse(window.isOpaque)
            XCTAssertEqual(window.backgroundColor.alphaComponent,0)
            other.apply(to:window)
            XCTAssertEqual(window.appearance?.name,other.dark ? .darkAqua : .aqua)
            XCTAssertTrue(window.isOpaque)
            XCTAssertEqual(window.backgroundColor.alphaComponent,1)
        }
    }

    @MainActor
    func testOnlyOneWindowBackdropAndRespectReducedTransparency() async throws {
        _ = NSApplication.shared
        let size = AssistantWindow.size
        let window = NSWindow(contentRect:CGRect(origin:.zero,size:size),
                              styleMask:[.borderless],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        Theme.liquid.apply(to:window)
        func countFrost(_ view:NSView) -> Int {
            let selfCount: Int
            if let material = view as? NSVisualEffectView,material.blendingMode == .behindWindow,
               material.material == .sidebar { selfCount = 1 } else { selfCount = 0 }
            return selfCount + view.subviews.map(countFrost).reduce(0,+)
        }
        for solid in [false,true] {
            let root = StudioBackdrop(theme:.liquid,window:true)
                .frame(width:size.width,height:size.height).environment(\.solidMaterials,solid)
            let view = NSHostingView(rootView:root)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let systemOpaque = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ||
                NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            XCTAssertEqual(countFrost(view),solid || systemOpaque ? 0 : 1)
        }
    }

    @MainActor
    func testPrimaryAndSecondaryTextContrastInBothAppearances() async {
        let colors = Theme.liquid.palette
        for scheme in [ColorScheme.light,.dark] {
            var env = EnvironmentValues()
            env.colorScheme = scheme
            func luminance(_ color:Color) -> Double {
                let resolved = color.resolve(in:env)
                return 0.2126*Double(resolved.linearRed) + 0.7152*Double(resolved.linearGreen)
                    + 0.0722*Double(resolved.linearBlue)
            }
            let base = luminance(colors.background)
            for text in [colors.ink,colors.muted,colors.accent,Theme.liquid.good,Theme.liquid.ram] {
                let ink = luminance(text)
                let ratio = (max(base,ink)+0.05)/(min(base,ink)+0.05)
                XCTAssertGreaterThanOrEqual(ratio,4.5,"\(scheme) \(text)")
            }
        }
    }
}
