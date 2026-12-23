import AppKit
import RouteKitCore
import RouteKitDomain

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var hasPending: () -> Bool = { false }
    var applyThenQuit: () async -> Bool = { true }
    var discardPending: () async -> Void = {}
    var showMenuBar = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard hasPending() else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = Strings.pendingQuitMessage
        alert.addButton(withTitle: Strings.quitApply)
        alert.addButton(withTitle: Strings.quitDiscard)
        alert.addButton(withTitle: Strings.cancel)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            Task { @MainActor in
                let ok = await applyThenQuit()
                NSApp.reply(toApplicationShouldTerminate: ok)
            }
            return .terminateLater
        case .alertSecondButtonReturn:
            Task { @MainActor in
                await discardPending()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        default:
            return .terminateCancel
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !showMenuBar
    }
}
