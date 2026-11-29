import SplitterCore
import SwiftUI

struct LinksView: View {
    static let rowHeight: CGFloat = 28

    @ObservedObject var model: LinksModel
    @ObservedObject private var activity: Activity

    init(model: LinksModel) {
        self.model = model
        activity = model.activity
    }

    var body: some View {
        VStack(spacing: 0) {
            Messages(activity: activity, notice: $model.notice)
            Form {
                router
                Group {
                    switcher
                    order
                }
                .disabled(!model.isInstalled || activity.isBusy)
            }
            .formStyle(.grouped)
        }
        .confirmationDialog("Is another browser your default browser?",
                            isPresented: $model.isAskingWhetherAnotherBrowserIsTheDefault) {
            Button("Another Browser Is the Default. Remove the Router") {
                Task { await model.removeAfterTheUserSaidAnotherBrowserIsTheDefault() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("macOS did not say which browser is the default. Check it in System Settings, under Desktop & Dock. "
                + "The router must not be the default browser when it is removed.")
        }
    }

    private var router: some View {
        Section {
            Toggle("Open links with Brave Link Router", isOn: isInstalled).disabled(activity.isBusy)
            LabeledContent("Router", value: model.statusText)
            LabeledContent("Default browser") {
                Text(model.defaultBrowserText)
                Button("Make Default…") {
                    Task { await model.makeDefaultBrowser() }
                }
                .disabled(!model.isInstalled || model.isDefaultBrowser || activity.isBusy)
            }
        } footer: {
            Text("The router is a small app without a window. As the default browser, it passes each clicked link to "
                + "the Brave profile you used last.")
        }
    }

    private var switcher: some View {
        Section {
            Picker("Time to choose a profile", selection: switcherSeconds) {
                ForEach(model.switcherChoices, id: \.self) { seconds in
                    Text(LinksModel.switcherText(for: seconds)).tag(seconds)
                }
            }
            Picker("Profile to start when none was used before", selection: defaultProfile) {
                Text("None").tag(String?.none)
                ForEach(defaultProfileChoices, id: \.self) { name in
                    Text(name).tag(String?.some(name))
                }
            }
        } header: {
            Text("Switcher")
        } footer: {
            Text("The switcher is a small panel. It appears when a link is clicked while more than one Brave is open.")
        }
    }

    private var order: some View {
        Section {
            List {
                ForEach(model.settings.order, id: \.text) { profile in
                    Label(profile.text, systemImage: "line.3.horizontal")
                }
                .onMove { offsets, destination in
                    Task { await model.moveProfiles(from: offsets, to: destination) }
                }
            }
            .frame(height: LinksView.rowHeight * CGFloat(max(model.settings.order.count, 1)) + 12)
        } header: {
            Text("Order in the switcher")
        } footer: {
            Text("Drag a profile to move it. The first nine get a number key.")
        }
    }

    private var defaultProfileChoices: [String] {
        let known = model.settings.order.map(\.text)
        let stored = model.settings.defaultProfile.map(\.text)
        return known + [stored].compactMap { $0 }.filter { !known.contains($0) }
    }

    private var isInstalled: Binding<Bool> {
        Binding(get: { model.isInstalled }, set: { wanted in Task { await model.setInstalled(wanted) } })
    }

    private var switcherSeconds: Binding<Double> {
        Binding(get: { model.settings.switcherSeconds },
                set: { seconds in Task { await model.setSwitcherSeconds(seconds) } })
    }

    private var defaultProfile: Binding<String?> {
        Binding(get: { model.settings.defaultProfile?.text },
                set: { name in Task { await model.setDefaultProfile(name.flatMap { ProfileName($0) }) } })
    }
}
