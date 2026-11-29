import SwiftUI

@main
struct BrowserProfileSplitterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        umask(0o077)
    }

    var body: some Scene {
        Window(AppName.text, id: "main") {
            RootView(model: delegate.model)
                .frame(minWidth: 720, minHeight: 640)
        }
        .defaultSize(width: 860, height: 720)
        .commands {
            AppCommands(model: delegate.model)
        }
    }
}
