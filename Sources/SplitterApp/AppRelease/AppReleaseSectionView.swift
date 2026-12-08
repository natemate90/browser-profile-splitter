import SwiftUI

struct AppReleaseSectionView: View {
    @ObservedObject var model: AppReleaseModel

    var body: some View {
        Section {
            Toggle("Check for a new version of this app every day", isOn: checksDaily)
            HStack {
                Spacer()
                Button("Check Now", action: model.checkNow).disabled(!model.canCheck)
            }
        } header: {
            Text("This app")
        } footer: {
            Text("The app asks \(AppReleaseModel.feedAddress). GitHub sees your IP address. A new version is "
                + "installed only when you click \"Install Update\", and only if it is signed with this app's key.")
        }
    }

    private var checksDaily: Binding<Bool> {
        Binding(get: { model.checksDaily }, set: model.setChecksDaily)
    }
}
