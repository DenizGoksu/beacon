import Carbon.HIToolbox

/// Tek bir genel klavye kısayolu (ör. ⌥ Boşluk).
///
/// Carbon'un `RegisterEventHotKey` API'si kullanılır: yalnızca kaydedilen tuş
/// birleşimi Beacon'a bildirilir; diğer tuşlar görülmez, bu yüzden Erişilebilirlik
/// ya da Giriş İzleme izni gerekmez. Başka bir uygulama aynı kısayolu aldıysa
/// kayıt başarısız olur ve kısayol yok sayılır.
final class GlobalHotkey {
    var onPress: (() -> Void)?

    private let id: UInt32
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x4164_6121 // "Beacon!"

    /// Her kısayol ayrı bir numarayla kaydedilir; olaylar numarasına göre ayrılır.
    init(id: UInt32) { self.id = id }

    /// Kayıt başarılıysa (ya da kısayol kapalıysa) true.
    @discardableResult
    func register(_ combo: HotkeyCombo?) -> Bool {
        unregister()
        guard let combo else { return true }

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let hotkey = Unmanaged<GlobalHotkey>.fromOpaque(userData).takeUnretainedValue()
            var pressed = EventHotKeyID()
            let read = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                         nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            // Başka bir Beacon kısayoluysa sıradaki işleyiciye bırakılır.
            guard read == noErr, pressed.signature == GlobalHotkey.signature, pressed.id == hotkey.id else {
                return OSStatus(eventNotHandledErr)
            }
            DispatchQueue.main.async { hotkey.onPress?() }
            return noErr
        }, 1, &eventType, context, &handler)
        guard status == noErr else { return false }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        guard RegisterEventHotKey(combo.keyCode, combo.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKey) == noErr else {
            unregister()
            return false
        }
        return true
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
    }

    isolated deinit { unregister() }
}

struct HotkeyCombo {
    let keyCode: UInt32
    let modifiers: UInt32
}

extension SearchHotkey {
    var combo: HotkeyCombo? {
        switch self {
        case .off: return nil
        case .optionSpace: return HotkeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
        case .controlOptionSpace: return HotkeyCombo(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey | controlKey))
        }
    }
}

extension ClipboardHotkey {
    /// V tuşu konuma göre seçilir (kVK_ANSI_V); Türkçe Q klavyede de aynı yerdedir.
    var combo: HotkeyCombo? {
        switch self {
        case .off: return nil
        case .controlOptionV: return HotkeyCombo(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(controlKey | optionKey))
        case .shiftCommandV: return HotkeyCombo(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(shiftKey | cmdKey))
        }
    }
}

extension AssistantHotkey {
    var combo: HotkeyCombo? {
        switch self {
        case .off: return nil
        case .controlOptionC: return HotkeyCombo(keyCode: UInt32(kVK_ANSI_C), modifiers: UInt32(controlKey | optionKey))
        case .controlOptionA: return HotkeyCombo(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(controlKey | optionKey))
        }
    }
}
