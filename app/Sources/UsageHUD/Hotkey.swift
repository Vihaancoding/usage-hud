import Carbon.HIToolbox

struct HotkeySpec {
    var keyCode = UInt32(kVK_ANSI_U)
    var modifiers = UInt32(optionKey)
}

@MainActor
final class Hotkey {
    private var ref: EventHotKeyRef?
    private let id: UInt32
    nonisolated(unsafe) private static var handlers: [UInt32: @MainActor () -> Void] = [:]
    nonisolated(unsafe) private static var installed = false
    nonisolated(unsafe) private static var nextID: UInt32 = 1

    init() {
        id = Hotkey.nextID
        Hotkey.nextID += 1
    }

    func register(_ spec: HotkeySpec = HotkeySpec(), onPress: @escaping @MainActor () -> Void) -> Bool {
        guard Hotkey.installHandler() else { return false }
        unregister()
        Hotkey.handlers[id] = onPress
        let hid = EventHotKeyID(signature: OSType(0x55484B59), id: id)
        return RegisterEventHotKey(spec.keyCode, spec.modifiers, hid, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        Hotkey.handlers[id] = nil
    }

    private static func installHandler() -> Bool {
        if installed { return true }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hid = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hid)
            let key = hid.id
            DispatchQueue.main.async { MainActor.assumeIsolated { Hotkey.handlers[key]?() } }
            return noErr
        }, 1, &type, nil, nil)
        installed = status == noErr
        return installed
    }
}
