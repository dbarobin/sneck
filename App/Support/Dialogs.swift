import AppKit
import SneckCore
import SneckSwitches

@MainActor
final class Dialogs: Prompting {
    func confirm(title: String, message: String, button: String, timeout: Int? = nil) async -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: button)
        let cancel = alert.addButton(withTitle: tr(timeout == nil ? "button.cancel" : "button.revert"))
        cancel.keyEquivalent = "\u{1b}"

        var countdown: Timer?
        if var left = timeout {
            let base = cancel.title
            cancel.title = "\(base) (\(left))"
            let timer = Timer(timeInterval: 1, repeats: true) { _ in
                MainActor.assumeIsolated {
                    left -= 1
                    cancel.title = "\(base) (\(left))"
                    if left <= 0 { NSApp.stopModal(withCode: .alertSecondButtonReturn) }
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            countdown = timer
        }
        let answer = await run(alert)
        countdown?.invalidate()
        return answer == .alertFirstButtonReturn
    }

    func show(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        Task { _ = await run(alert) }
    }

    /// Starts the modal session from the run loop. Started from a task it would hold up the main
    /// queue, and with it every other task, until the alert is closed.
    private func run(_ alert: NSAlert) async -> NSApplication.ModalResponse {
        await withCheckedContinuation { continuation in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    NSApp.activate(ignoringOtherApps: true)
                    alert.window.level = .floating
                    let answer = alert.runModal()
                    alert.window.orderOut(nil)
                    continuation.resume(returning: answer)
                }
            }
        }
    }
}
