import AppKit
import Carbon.HIToolbox
import SneckCore

/// System-wide shortcuts. Carbon hot keys need no permission, unlike event taps.
@MainActor
final class HotKeyCenter {
    var onPress: ((SwitchID) -> Void)?
    private var registered: [SwitchID: (number: UInt32, reference: EventHotKeyRef)] = [:]
    private var next: UInt32 = 1
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x534E_434B // "SNCK"

    func register(_ combo: KeyCombo, for id: SwitchID) -> Bool {
        unregister(id)
        installHandler()
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, EventHotKeyID(signature: Self.signature, id: next),
                                         GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        registered[id] = (next, reference)
        next += 1
        return true
    }

    func unregister(_ id: SwitchID) {
        if let entry = registered.removeValue(forKey: id) { UnregisterEventHotKey(entry.reference) }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return noErr }
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &key)
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
            let number = key.id
            MainActor.assumeIsolated {
                if let id = center.registered.first(where: { $0.value.number == number })?.key { center.onPress?(id) }
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    static func isUsedBySystem(_ combo: KeyCombo) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return keys.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true && $0[kHISymbolicHotKeyCode] as? UInt32 == combo.keyCode
                && $0[kHISymbolicHotKeyModifiers] as? UInt32 == combo.modifiers
        }
    }
}

extension KeyCombo {
    /// `nil` for a key that would get in the way of typing.
    init?(_ event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.control) { modifiers |= controlKey }
        let isFunctionKey = Self.functionKeys[Int(event.keyCode)] != nil
        guard modifiers != 0 || isFunctionKey else { return nil }
        if flags.contains(.shift) { modifiers |= shiftKey }
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(modifiers))
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_ANSI_KeypadEnter: "⌤",
    ]

    /// One entry per key, in the order macOS shows them.
    var keys: [String] {
        let flags = Int(modifiers), code = Int(keyCode)
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")].filter { flags & $0.0 != 0 }.map(\.1)
        return symbols + [Self.functionKeys[code] ?? Self.namedKeys[code] ?? Self.character(keyCode) ?? "#\(keyCode)"]
    }

    var display: String { keys.joined() }

    /// What the key types on the current keyboard layout.
    private static func character(_ keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0, length = 0, characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { buffer in
            UCKeyTranslate(buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}
