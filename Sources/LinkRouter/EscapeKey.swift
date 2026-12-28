import Carbon.HIToolbox

@MainActor
final class EscapeKey {
    private static let signature = OSType(0x4250_5345)

    private let pressed: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(pressed: @escaping () -> Void) {
        self.pressed = pressed
    }

    func listen() {
        guard handler == nil else { return }
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<EscapeKey>.fromOpaque(context).takeUnretainedValue().pressed() }
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installed == noErr else { return }
        let registered = RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: EscapeKey.signature, id: 1),
                                             GetApplicationEventTarget(), 0, &hotKey)
        if registered != noErr { stop() }
    }

    func stop() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
    }
}
