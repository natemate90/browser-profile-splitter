import SplitterCore
import SwiftUI

struct AdvancedView: View {
    let services: Services
    @ObservedObject var longWork: LongWork
    let afterUninstall: () async -> Void
    @State private var removal: RemovalModel?

    var body: some View {
        Form {
            Section("Where things are stored") {
                LabeledContent("Profile apps and the link router", value: PlainText.path(services.places.profileAppsAndRouter))
                LabeledContent("Everything else", value: PlainText.path(services.places.everythingElse))
                LabeledContent("The daily check", value: PlainText.path(services.places.dailyCheck))
            }
            Section {
                LabeledContent("Remove every profile app, the link router, the daily check and the fetched Brave") {
                    Button("Uninstall Everything…") {
                        removal = RemovalModel(of: .everything, services: services, longWork: longWork)
                    }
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
            RemovalSheetView(model: removal, longWork: longWork, onDone: afterUninstall)
        }
    }
}
