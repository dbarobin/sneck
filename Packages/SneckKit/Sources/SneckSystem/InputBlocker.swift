import AppKit
import CoreGraphics
import SneckCore

/// Swallows input events until it is stopped or Esc is held.
@MainActor
public final class InputBlocker {
    public enum Scope: Sendable { case keyboard, everything }
    public static let holdDuration: TimeInterval = 3

    /// From 0 to 1 while Esc is held.
    public var onHoldProgress: ((Double) -> Void)?
    public var onEscape: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var heldSince: Date?
    private var timer: Timer?

    public init() {}

    public func start(_ scope: Scope) -> Bool {
        stop()
        var types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        if scope == .everything {
            types += [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
                      .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel]
        }
        // Media and brightness keys arrive as system-defined events; gestures have their own type.
        let systemDefined: UInt64 = 1 << 14, gesture: UInt64 = 1 << 29
        var mask = types.reduce(systemDefined) { $0 | (1 << UInt64($1.rawValue)) }
        if scope == .everything { mask |= gesture }

        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return nil }
            let blocker = Unmanaged<InputBlocker>.fromOpaque(context).takeUnretainedValue()
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            // The tap's run loop source is on the main run loop.
            MainActor.assumeIsolated { blocker.handle(type, keyCode) }
            return nil
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    public func stop() {
        release()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        source = nil
        tap = nil
    }

    private func handle(_ type: CGEventType, _ keyCode: Int64) {
        let escape: Int64 = 53
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // The key-up may have been missed.
            release()
        case .keyDown where keyCode == escape: hold()
        case .keyDown, .keyUp: release()
        default: break
        }
    }

    private func hold() {
        guard heldSince == nil else { return }
        heldSince = .now
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let heldSince else { return }
        let progress = Date.now.timeIntervalSince(heldSince) / Self.holdDuration
        onHoldProgress?(min(progress, 1))
        if progress >= 1 {
            release()
            onEscape?()
        }
    }

    private func release() {
        timer?.invalidate()
        timer = nil
        guard heldSince != nil else { return }
        heldSince = nil
        onHoldProgress?(0)
    }
}
