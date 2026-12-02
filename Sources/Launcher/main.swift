import AppKit
import SplitterCore

let secondsUntilAlertGivesUp: TimeInterval = 82_800

final class ReopenHandler: NSObject, NSApplicationDelegate {
    var reopen: () -> Void = {}

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        reopen()
        return false
    }
}

let reopenHandler = ReopenHandler()

func showAlert(_ text: String) {
    NSApplication.shared.delegate = reopenHandler
    NSApp.setActivationPolicy(.accessory)
    let alert = NSAlert()
    alert.messageText = "Browser Profile Splitter"
    alert.informativeText = text
    alert.addButton(withTitle: "OK")
    let givingUp = Timer(timeInterval: secondsUntilAlertGivesUp, repeats: false) { _ in NSApp.abortModal() }
    RunLoop.main.add(givingUp, forMode: .modalPanel)
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
    givingUp.invalidate()
}

umask(0o077)
let session = LauncherSession(executable: Bundle.main.executableURL, arguments: CommandLine.arguments, show: showAlert)
reopenHandler.reopen = session.reopen
exit(session.run())
