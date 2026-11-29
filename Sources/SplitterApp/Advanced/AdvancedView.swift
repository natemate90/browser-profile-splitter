import SplitterCore
import SwiftUI

struct AdvancedView: View {
    let core: Core
    let afterUninstall: () async -> Void
    @State private var removal: RemovalModel?

    var body: some View {
        Form {
            Section("Where things are stored") {
                LabeledContent("Profile apps and the link router", value: "~/Applications")
                LabeledContent("Everything else", value: "~/Library/Application Support/BraveProfiles")
                LabeledContent("The daily check", value: "~/Library/LaunchAgents/local.brave-profiles.update.plist")
            }
            Section {
                LabeledContent("Remove every profile app, the link router, the daily check and the fetched Brave") {
                    Button("Uninstall Everything…") { removal = .ofEverything(core: core) }
                }
            } header: {
                Text("Uninstall")
            } footer: {
                Text("You see the full list first. Profile data is kept unless you choose to delete it. "
                    + "This app stays. Drag it to the Trash afterwards.")
            }
            Section {
                LabeledContent("Version", value: ProductVersion.text)
            } footer: {
                Text(AboutPanel.credits)
            }
        }
        .formStyle(.grouped)
        .sheet(item: $removal) { removal in
            RemovalSheet(model: removal, confirmTitle: "Uninstall", onDone: afterUninstall)
        }
    }
}
