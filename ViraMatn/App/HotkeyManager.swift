import Carbon
import Foundation
import ViraMatnCore

@MainActor
public final class HotkeyManager {
    nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    nonisolated(unsafe) private var handlerRef: EventHandlerRef?
    private var onTrigger: @MainActor () -> Void

    private static let signature: OSType = 0x564D544E // 'VMTN'

    public init(binding: HotkeyBinding, onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
        installEventHandlerIfNeeded()
        register(binding)
    }

    public func update(binding: HotkeyBinding) {
        unregister()
        register(binding)
    }

    public func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installEventHandlerIfNeeded() {
        guard handlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        var installedRef: EventHandlerRef?

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let rawAddress = Int(bitPattern: userData)
                Task { @MainActor in
                    guard let ptr = UnsafeMutableRawPointer(bitPattern: rawAddress) else { return }
                    let manager = Unmanaged<HotkeyManager>.fromOpaque(ptr).takeUnretainedValue()
                    manager.handleTrigger()
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &installedRef
        )

        if status == noErr {
            self.handlerRef = installedRef
        }
    }

    private func register(_ binding: HotkeyBinding) {
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            self.hotKeyRef = ref
        }
    }

    private func handleTrigger() {
        onTrigger()
    }

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
    }
}
