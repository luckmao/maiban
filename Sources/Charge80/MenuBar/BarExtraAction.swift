import AppKit
import ApplicationServices

/// Only called for an explicit click in the compact shelf. Constrain AX
/// dispatch to one matching *extra*, never the app's ordinary menu bar.
enum BarExtraAction {
    static func press(_ item: BarItem) -> Bool {
        guard BarDrag.permitted, item.pid != getpid(), BarThumbnail.allowed(item) else { return false }
        let app = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(app,0.25)
        func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element,name as CFString,&raw) == .success else { return nil }
            return raw
        }
        guard let raw = attr(app,kAXExtrasMenuBarAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID(),
              let children = attr(raw as! AXUIElement,kAXChildrenAttribute) as? [AXUIElement] else { return false }
        let matches = children.filter { child in
            var owner: pid_t = 0
            var origin = CGPoint.zero
            var size = CGSize.zero
            guard AXUIElementGetPid(child,&owner) == .success, owner == item.pid,
                  attr(child,kAXRoleAttribute) as? String == kAXMenuBarItemRole,
                  let xy = attr(child,kAXPositionAttribute), CFGetTypeID(xy) == AXValueGetTypeID(),
                  let wh = attr(child,kAXSizeAttribute), CFGetTypeID(wh) == AXValueGetTypeID(),
                  AXValueGetValue(xy as! AXValue,.cgPoint,&origin),
                  AXValueGetValue(wh as! AXValue,.cgSize,&size),
                  size.width > 0, size.height > 0 else { return false }
            let bounds = CGRect(origin:origin,size:size)
            return abs(bounds.midX-item.frame.midX) < 3 && abs(bounds.midY-item.frame.midY) < 6
        }
        guard matches.count == 1, let match = matches.first else { return false }
        return AXUIElementPerformAction(match,kAXPressAction as CFString) == .success
    }
}
