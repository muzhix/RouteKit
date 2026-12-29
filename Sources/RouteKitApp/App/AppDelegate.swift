import AppKit
import RouteKitCore
import RouteKitDomain

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var hasPending: () -> Bool = { false }
    var applyThenQuit: () async -> Bool = { true }
    var discardPending: () async -> Void = {}
    var showMenuBar = false
    var pendingCloseWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        AppearanceController.startObserving()
        AppearanceController.apply(.system)
        NSApp.activate(ignoringOtherApps: true)
        attachWindowDelegates()
    }

    func attachWindowDelegates() {
        for window in NSApp.windows where window.isVisible || window.contentView != nil {
            window.delegate = self
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        switch confirmPendingIfNeeded() {
        case .none:
            return .terminateNow
        case .cancel:
            return .terminateCancel
        case .discardAndQuit:
            Task { @MainActor in
                await discardPending()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        case .applyAndQuit:
            Task { @MainActor in
                let ok = await applyThenQuit()
                NSApp.reply(toApplicationShouldTerminate: ok)
            }
            return .terminateLater
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        attachWindowDelegates()
        switch confirmPendingIfNeeded() {
        case .none:
            return true
        case .cancel:
            return false
        case .discardAndQuit:
            Task { @MainActor in
                await discardPending()
                sender.close()
                if !showMenuBar {
                    NSApp.terminate(nil)
                }
            }
            return false
        case .applyAndQuit:
            pendingCloseWindow = sender
            Task { @MainActor in
                let ok = await applyThenQuit()
                if ok {
                    pendingCloseWindow?.close()
                    pendingCloseWindow = nil
                    if !showMenuBar {
                        NSApp.terminate(nil)
                    }
                } else {
                    pendingCloseWindow = nil
                }
            }
            return false
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !showMenuBar
    }

    private func confirmPendingIfNeeded() -> QuitDecision? {
        guard hasPending() else { return nil }
        let alert = NSAlert()
        alert.messageText = Strings.pendingQuitMessage
        alert.informativeText = Strings.pendingQuitInformative
        alert.addButton(withTitle: Strings.quitApply)
        alert.addButton(withTitle: Strings.quitDiscard)
        alert.addButton(withTitle: Strings.cancel)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            return .applyAndQuit
        case .alertSecondButtonReturn:
            return .discardAndQuit
        default:
            return .cancel
        }
    }
}
