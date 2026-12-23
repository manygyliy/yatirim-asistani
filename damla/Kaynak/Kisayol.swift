import Carbon.HIToolbox
import Foundation

/// Her yerde çalışan klavye kısayolları. Yazılanları dinlemez, izin istemez.
final class HotKeys {
    static let shared = HotKeys()
    private var actions: [UInt32: () -> Void] = [:]
    private var references: [EventHotKeyRef] = []
    private var installed = false

    /// Control + Option + verilen tuş.
    func register(_ key: Int, action: @escaping () -> Void) {
        install()
        let number = UInt32(actions.count + 1)
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x444D_4C41, id: number)
        let status = RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else {
            NSLog("Damla: kısayol alınamadı (%d)", status)
            return
        }
        actions[number] = action
        references.append(reference)
    }

    fileprivate func run(_ number: UInt32) { actions[number]?() }

    private func install() {
        guard !installed else { return }
        installed = true
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr else { return status }
            let number = id.id
            DispatchQueue.main.async { HotKeys.shared.run(number) }
            return noErr
        }, 1, &type, nil, nil)
    }
}
