import SplitterCore
import SwiftUI

struct AppReleaseSectionView: View {
    @ObservedObject var model: AppReleaseModel

    var body: some View {
        Section {
            Toggle(isOn: isOn) {
                Text("Check for a new version of this app")
                Text(verbatim: AppRelease.checkAddress)
            }
            if let problem = model.problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
        } header: {
            Text("This app")
        } footer: {
            Text("The app asks this address when its main window opens and when you turn this on. GitHub sees your IP "
                + "address. Nothing is downloaded or installed until you do it yourself.")
        }
    }

    private var isOn: Binding<Bool> {
        Binding(get: { model.isOn }, set: { wanted in Task { await model.setOn(wanted) } })
    }
}
