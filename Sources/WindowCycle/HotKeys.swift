import Cocoa
import Carbon

/// Register only the configured combinations. Release them while an excluded
/// application is frontmost, including our own shortcut recorder.
@MainActor
final class HotKeys {
    private static let signature: OSType = 0x57434C45
    private var handler: EventHandlerRef?
    private var bindings: [EventHotKeyRef] = []
    private var escapes: [EventHotKeyRef] = []
    private var configuredKey: Int?
    private var modifiers: UInt32 = 0
    var pressed: ((Bool) -> Void)?
    var cancelled: (() -> Void)?
    var registered: Bool { bindings.count == 2 }

    func configure(active: Bool) {
        guard active else {
            clear()
            return
        }
        var flags: UInt32 = 0
        if Settings.flags.contains(.maskCommand) { flags |= UInt32(cmdKey) }
        if Settings.flags.contains(.maskControl) { flags |= UInt32(controlKey) }
        if Settings.flags.contains(.maskAlternate) { flags |= UInt32(optionKey) }
        if registered, configuredKey == Settings.key, modifiers == flags { return }
        clear()
        if handler == nil {
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let context, let event else { return OSStatus(eventNotHandledErr) }
                var key = EventHotKeyID()
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size,
                    nil, &key) == noErr else { return OSStatus(eventNotHandledErr) }
                let owner = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    guard key.signature == HotKeys.signature else { return OSStatus(eventNotHandledErr) }
                    if key.id >= 3 { owner.cancelled?() }
                    else { owner.pressed?(key.id == 2) }
                    return noErr
                }
            }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else { return }
        }
        configuredKey = Settings.key
        modifiers = flags
        bindings = pair(key: UInt32(Settings.key), firstID: 1)
        if !registered { clear() }
    }

    private func pair(key: UInt32, firstID: UInt32) -> [EventHotKeyRef] {
        [UInt32(0),1].compactMap { shift in
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: firstID + shift)
            let flags = modifiers | (shift == 0 ? 0 : UInt32(shiftKey))
            guard RegisterEventHotKey(key,flags,id,GetApplicationEventTarget(),0,&ref) == noErr else { return nil }
            return ref
        }
    }

    func trackEscape(_ active: Bool) {
        if active && registered && escapes.isEmpty { escapes = pair(key: 53, firstID: 3) }
        if !active {
            escapes.forEach { UnregisterEventHotKey($0) }
            escapes.removeAll()
        }
    }

    private func clear() {
        trackEscape(false)
        bindings.forEach { UnregisterEventHotKey($0) }
        bindings.removeAll()
        configuredKey = nil
    }
}
