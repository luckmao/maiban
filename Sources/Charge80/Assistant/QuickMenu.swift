import SwiftUI

/// NSPopover needs an on-screen view even when both controls and the
/// numeric meter are out of sight. No item or gap is left in the menu bar.
@MainActor
final class TemporaryMenuAnchor {
    private var panel: NSPanel?

    func show() -> NSView? {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        else { return nil }
        let bounds = screen.visibleFrame
        let rect = NSRect(x: bounds.maxX - ChargePanel.size.width / 2 - 24, y: bounds.maxY - 1, width: 1, height: 1)
        let anchor = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        anchor.backgroundColor = .clear
        anchor.isOpaque = false
        anchor.hasShadow = false
        anchor.hidesOnDeactivate = false
        anchor.ignoresMouseEvents = true
        anchor.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        anchor.level = .statusBar
        anchor.orderFrontRegardless()
        panel = anchor
        return anchor.contentView
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

/// A single native, non-detachable popover shared by all menu entry points.
@MainActor
final class QuickMenu: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private let keyboardAnchor = TemporaryMenuAnchor()
    private weak var anchor: NSView?
    private var currentTheme: Theme?
    private var outsideClick: Any?
    private var resign: NSObjectProtocol?
    private var dismissedPress: Int?
    var content: (() -> MiniPanel?)?
    var visibility: ((Bool) -> Void)?
    var isShown: Bool { popover.isShown }
    var frame: CGRect? { popover.contentViewController?.view.window?.frame }

    override init() {
        super.init()
        popover.delegate = self
        popover.behavior = .transient
        popover.animates = false
    }

    func presentFromKeyboard() {
        guard !isShown, let view = keyboardAnchor.show() else { return }
        present(at: view, toggle: false)
        if !isShown { keyboardAnchor.hide() }
    }

    func present(at button: NSView, toggle: Bool = true) {
        // On some versions of AppKit the transient popover closes on mouse
        // down. Don't open it again when the status button sends mouse up.
        if toggle, let event = NSApp.currentEvent, event.type == .leftMouseUp,
           dismissedPress == event.eventNumber {
            dismissedPress = nil
            return
        }
        dismissedPress = nil
        if popover.isShown {
            let same = anchor === button
            if toggle || !same { close() }
            if same { return }
        }
        guard let screen = button.window?.screen, let panel = content?() else { return }
        anchor = button
        let size = ChargePanel.size
        let available = screen.visibleFrame
        let scale = min(1, (available.height - 32) / size.height, (available.width - 20) / size.width)
        let fitted = CGSize(width:floor(size.width*scale),height:floor(size.height*scale))
        let root = panel
            .scaleEffect(scale)
            .frame(width:fitted.width,height:fitted.height)
            .onExitCommand { [weak self] in self?.close() }
        let host = NSHostingController(rootView:root)
        host.sizingOptions = []
        popover.contentViewController = host
        popover.contentSize = fitted
        applyTheme(panel.model.theme)
        popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        guard popover.isShown else { reset(); return }
        host.view.window?.makeKey()
    }

    func applyTheme(_ theme: Theme) {
        guard currentTheme != theme else { return }
        currentTheme = theme
        popover.appearance = theme.appearance
    }

    func close() {
        if popover.isShown { popover.close() }
    }

    private func reset() {
        keyboardAnchor.hide()
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        if let resign { NotificationCenter.default.removeObserver(resign) }
        outsideClick = nil
        resign = nil
        popover.contentViewController = nil
        anchor = nil
    }

    func popoverShouldDetach(_ popover: NSPopover) -> Bool { false }

    func popoverDidShow(_ notification: Notification) {
        // An accessory may show its popover without becoming the active app.
        // Observe only outside mouse downs while visible, never keys or motion.
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown]) { [weak self] _ in
            self?.close()
        }
        resign = NotificationCenter.default.addObserver(forName:NSApplication.didResignActiveNotification,
                                                         object:NSApp,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        visibility?(true)
    }

    func popoverWillClose(_ notification: Notification) {
        if let event = NSApp.currentEvent, event.type == .leftMouseDown, event.window === anchor?.window {
            dismissedPress = event.eventNumber
        }
    }

    func popoverDidClose(_ notification: Notification) {
        reset()
        visibility?(false)
    }
}
