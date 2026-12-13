import AppKit
@preconcurrency import ApplicationServices
import Carbon.HIToolbox
import IOKit.hidsystem

/// A session-scoped, active filter. No key characters or history are collected.
final class KeyboardFilter: KeyboardBlocking {
    enum Failure: Error { case needsAccess, unavailable }

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var onEscape: ((Bool) -> Void)?
    private var interrupted = false

    var isActive: Bool {
        guard !interrupted, let port, CFMachPortIsValid(port), !IsSecureEventInputEnabled() else { return false }
        return CGEvent.tapIsEnabled(tap: port)
    }

    func start(onEscape: @escaping (Bool) -> Void) throws(Failure) {
        guard AXIsProcessTrusted() else { throw .needsAccess }
        guard !IsSecureEventInputEnabled() else { throw .unavailable }
        let mask = NSEvent.EventTypeMask([.keyDown, .keyUp, .flagsChanged, .systemDefined])
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask.rawValue),
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                // The source is attached exclusively to the main run loop.
                let filter = Unmanaged<KeyboardFilter>.fromOpaque(context).takeUnretainedValue()
                let block = MainActor.assumeIsolated { filter.shouldBlock(type, event: event) }
                return block ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { throw .unavailable }

        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            throw .unavailable
        }

        self.port = port
        self.source = source
        self.onEscape = onEscape
        interrupted = false
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        guard isActive else {
            stop()
            throw .unavailable
        }
    }

    isolated deinit { stop() }

    func stop() {
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
        port = nil
        source = nil
        onEscape = nil
    }

    private func shouldBlock(_ type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The session timer will tear down the UI outside the C callback.
            interrupted = true
            return false
        case .keyDown, .keyUp:
            if event.getIntegerValueField(.keyboardEventKeycode) == kVK_Escape {
                onEscape?(type == .keyDown)
            }
            return true
        case .flagsChanged:
            return true
        default:
            // Only consume media-key events, never other system notifications.
            return type.rawValue == NSEvent.EventType.systemDefined.rawValue
                && NSEvent(cgEvent: event)?.subtype.rawValue == Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS)
        }
    }

    static func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
