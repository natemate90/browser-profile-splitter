import SplitterCore
import SwiftUI

@main
struct ProfileSplitterApp: App {
    static let manual = URL(string: "https://github.com/natemate90/browser-profile-splitter/tree/main/docs")

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel(core: .real(shipping: BundledPrograms.ofThisApp.shipped))

    init() {
        umask(0o077)
    }

    var body: some Scene {
        Window(AppName.text, id: "main") {
            RootView(model: model)
                .frame(minWidth: 720, minHeight: 480)
        }
        .defaultSize(width: 820, height: 560)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(AppName.text)", action: AboutPanel.show)
            }
            CommandGroup(replacing: .help) {
                if let manual = ProfileSplitterApp.manual {
                    Link("\(AppName.text) Manual", destination: manual)
                }
            }
        }
    }
}
