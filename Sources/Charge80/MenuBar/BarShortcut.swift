import Carbon.HIToolbox

@MainActor
protocol BarKeyBinding: AnyObject {
    var installed: Bool { get }
    func install(_ action: @escaping () -> Void) -> Bool
    func remove()
}

/// A registered shortcut, not a global key listener.
@MainActor
final class BarShortcut: BarKeyBinding {
    private var token: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var action: (() -> Void)?
    private static let identifier = EventHotKeyID(signature: 0x4338304D, id: 1)
    var installed: Bool { token != nil }

    func install(_ action: @escaping () -> Void) -> Bool {
        remove()
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x4338304D && key.id == 1 else { return OSStatus(eventNotHandledErr) }
            let shortcut = Unmanaged<BarShortcut>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { shortcut.action?() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        // A shared registration may succeed even when another app consumes
        // every press. It cannot safely replace the last visible entry.
        guard result == noErr,
              RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey),
                                  Self.identifier, GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &token) == noErr else {
            remove()
            return false
        }
        return true
    }

    func remove() {
        if let token { UnregisterEventHotKey(token) }
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        token = nil
        action = nil
    }
}
