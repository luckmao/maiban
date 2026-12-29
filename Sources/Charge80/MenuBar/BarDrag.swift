import AppKit
import ApplicationServices

/// Only used after an explicit drag in the layout editor. Restrict the drag
/// to a verified status item and a destination on the same physical menu bar.
enum BarDrag {
    static var permitted: Bool { AXIsProcessTrusted() && CGPreflightPostEventAccess() }

    struct Endpoints {
        let source: BarItem
        let target: BarItem
    }

    static func endpoints(for move: BarMove, layout: BarLayout) -> Endpoints? {
        guard let divider = layout.divider, divider.frame.width < 100, layout.canCollapse,
              let item = layout.all.first(where: { $0.id == move.source && $0.movable }),
              let target = (layout.all + [divider]).first(where: { $0.id == move.before }),
              item.id != target.id, target.key != "Clock", item.pid > 0, target.pid > 0,
              item.frame.minY == 0, target.frame.minY == 0, abs(item.frame.midY - target.frame.midY) < 4,
              item.frame.maxX <= layout.rightEdge + 2, target.frame.maxX <= layout.rightEdge + 2,
              (1...750).contains(item.frame.width), (1...750).contains(target.frame.width),
              (16...50).contains(item.frame.height), (16...50).contains(target.frame.height),
              layout.placement(source:item.id, before:target.id == divider.id ? nil : target.id,
                               inHidden:move.toHidden) == move else { return nil }
        return Endpoints(source:item,target:target)
    }

    static func path(for move: BarMove, layout: BarLayout) -> [CGPoint]? {
        guard let pair = endpoints(for:move,layout:layout) else { return nil }
        let item = pair.source, target = pair.target
        guard item.onScreen, target.onScreen, item.frame.minX > 0, target.frame.minX > 0 else { return nil }
        let y = item.frame.midY
        let a = item.frame.midX
        let b = target.frame.minX + 2
        let n = min(26, max(6, Int(abs(b-a)/16)))
        return (0...n).map { CGPoint(x: a + (b-a)*CGFloat($0)/CGFloat(n), y: y) }
    }

    /// Verify the exact frontmost window. A matching PID on its own isn't
    /// sufficient for apps with several menu extras.
    static func matches(_ entry: BarItem, at point: CGPoint) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID)
            as? [[String:Any]] ?? []
        guard let top = windows.first(where: { window in
            guard let level = window[kCGWindowLayer as String] as? Int, level >= BarInventory.statusLayer,
                  let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dictionary) else { return false }
            return frame.contains(point) && (window[kCGWindowAlpha as String] as? CGFloat ?? 1) > 0
        }) else { return false }
        return top[kCGWindowNumber as String] as? CGWindowID == entry.id
            && top[kCGWindowOwnerPID as String] as? pid_t == entry.pid
    }

    private static func stillPresent(_ item: BarItem) -> Bool {
        let info = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        guard let window = info.first(where:{ $0[kCGWindowNumber as String] as? CGWindowID == item.id }),
              let live = BarInventory.decode(window,display:CGDisplayBounds(CGMainDisplayID()),menuHeight:37) else { return false }
        return live.pid == item.pid && live.bundle == item.bundle && live.frame == item.frame
    }

    // WindowServer can lay out status items without hit-testable screen
    // coordinates. Route a Command move to the owning status window, with
    // no press at the occluded coordinates and no synthetic click count.
    @MainActor private static func moveByWindow(_ pair: Endpoints) async -> Bool {
        let item = pair.source, anchor = pair.target
        guard let sender = CGEventSource(stateID:.hidSystemState),
              let windowNumber = CGEventField(rawValue:0x33),
              stillPresent(item), stillPresent(anchor) else { return false }
        let remote = NSScreen.screens.reduce(CGRect.zero) { $0.union($1.frame) }
        let outside = CGPoint(x:remote.maxX + 4096, y:remote.height + 4096)
        let destination = CGPoint(x:anchor.frame.minX, y:anchor.frame.midY)
        func packet(_ phase: CGEventType, at point: CGPoint, window: CGWindowID) -> CGEvent? {
            guard let event = CGEvent(mouseEventSource:sender,mouseType:phase,mouseCursorPosition:point,
                                      mouseButton:.left) else { return nil }
            event.flags = phase == .leftMouseDown ? .maskCommand : []
            event.setIntegerValueField(.eventTargetUnixProcessID,value:Int64(item.pid))
            event.setIntegerValueField(.mouseEventClickState,value:0)
            for field in [windowNumber, .mouseEventWindowUnderMousePointer,
                          .mouseEventWindowUnderMousePointerThatCanHandleThisEvent] {
                event.setIntegerValueField(field,value:Int64(window))
            }
            return event
        }
        guard let begin = packet(.leftMouseDown,at:outside,window:item.id),
              let finish = packet(.leftMouseUp,at:destination,window:anchor.id),
              let cancel = packet(.leftMouseUp,at:.init(x:item.frame.midX,y:item.frame.midY),window:item.id)
        else { return false }
        func deliver(_ event: CGEvent) {
            event.post(tap:.cgSessionEventTap)
            event.postToPid(item.pid)
        }
        let cursor = CGEvent(source:nil)?.location
        deliver(begin)
        try? await Task.sleep(for:.milliseconds(85))
        let valid = !Task.isCancelled && permitted && NSRunningApplication(processIdentifier:anchor.pid) != nil
        deliver(valid ? finish : cancel)
        if let cursor, let now = CGEvent(source:nil)?.location,
           hypot(now.x-destination.x,now.y-destination.y) < 2 { CGWarpMouseCursorPosition(cursor) }
        return valid
    }

    @MainActor
    static func apply(_ move: BarMove, layout: BarLayout) async -> Bool {
        guard permitted, let pair = endpoints(for:move,layout:layout),
              !CGEventSource.buttonState(.combinedSessionState,button:.left),
              !CGEventSource.buttonState(.combinedSessionState,button:.right) else { return false }
        if !pair.source.onScreen || !pair.target.onScreen {
            return await moveByWindow(pair)
        }
        guard let path = path(for:move,layout:layout), let start = path.first, let end = path.last,
              matches(pair.source,at:start), matches(pair.target,at:end),
              let source = CGEventSource(stateID:.combinedSessionState) else { return false }
        let original = CGEvent(source: nil)?.location
        func mouse(_ type: CGEventType, _ point: CGPoint) -> CGEvent? {
            let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.mouseEventClickState, value: 1)
            return event
        }
        guard let down = mouse(.leftMouseDown, start), let up = mouse(.leftMouseUp, end) else { return false }
        down.post(tap: .cghidEventTap)
        try? await Task.sleep(for: .milliseconds(55))
        for point in path.dropFirst() {
            try? await Task.sleep(for: .milliseconds(14))
            mouse(.leftMouseDragged, point)?.post(tap: .cghidEventTap)
        }
        try? await Task.sleep(for: .milliseconds(35))
        up.post(tap: .cghidEventTap)
        if let original, let cursor = CGEvent(source: nil)?.location,
           hypot(cursor.x - end.x, cursor.y - end.y) < 3 {
            CGWarpMouseCursorPosition(original)
        }
        return true
    }
}
