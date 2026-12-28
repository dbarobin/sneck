import AppKit
import Observation
import SneckCore
import SneckSwitches
import SneckSystem
import SwiftUI

@MainActor @Observable
final class LockState {
    var holdProgress = 0.0
}

/// The black screens of Screen Clean and the banner of Lock Keyboard.
@MainActor
final class LockOverlayController: InputLockPresenting {
    private var windows: [NSWindow] = []
    private var state = LockState()
    private var screenObserver: (any NSObjectProtocol)?
    private var cursorHidden = false

    func show(_ scope: InputBlocker.Scope, onUnlock: @escaping @MainActor () -> Void) {
        hide()
        state = LockState()
        switch scope {
        case .everything:
            coverScreens()
            // A display plugged in while cleaning needs covering too.
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.coverScreens() }
                }
            NSCursor.hide()
            cursorHidden = true
        case .keyboard:
            let panel = OverlayPanel.make(KeyboardLockBanner(state: state, onUnlock: onUnlock), level: .statusBar)
            if let screen = NSScreen.main?.visibleFrame {
                panel.setFrameOrigin(NSPoint(x: screen.midX - panel.frame.width / 2, y: screen.maxY - panel.frame.height - 8))
            }
            panel.orderFrontRegardless()
            windows = [panel]
        }
    }

    private func coverScreens() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { screen in
            let panel = OverlayPanel.make(ScreenCleanView(state: state), level: .screenSaver)
            panel.backgroundColor = .black
            panel.isOpaque = true
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            return panel
        }
    }

    func update(holdProgress: Double) { state.holdProgress = holdProgress }

    func hide() {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        if cursorHidden { NSCursor.unhide() }
        cursorHidden = false
    }
}

private struct HoldRing: View {
    let progress: Double
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.2), lineWidth: 3)
            Circle().trim(from: 0, to: progress).stroke(Color.accentBlue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("esc").font(.system(size: size * 0.3, weight: .medium, design: .rounded))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct ScreenCleanView: View {
    let state: LockState

    var body: some View {
        VStack(spacing: 18) {
            HoldRing(progress: state.holdProgress, size: 64)
            Text(tr("clean.title")).font(.system(size: 20, weight: .medium))
            Text(tr("clean.exit", Int(InputBlocker.holdDuration))).font(.system(size: 14)).foregroundStyle(.secondary)
        }
        // Dim, so that smudges stay visible on the dark screen.
        .opacity(0.75)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .environment(\.colorScheme, .dark)
    }
}

struct KeyboardLockBanner: View {
    let state: LockState
    let onUnlock: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            HoldRing(progress: state.holdProgress, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("keyboard.title")).font(.system(size: 13, weight: .semibold))
                Text(tr("keyboard.exit", Int(InputBlocker.holdDuration))).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Button(tr("keyboard.unlock"), action: onUnlock).controlSize(.regular)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.12)))
        .padding(8)
        .fixedSize()
    }
}
