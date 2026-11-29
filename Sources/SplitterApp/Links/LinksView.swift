import SwiftUI

struct LinksView: View {
    static let rowHeight: CGFloat = 28

    @ObservedObject var model: LinksModel
    @ObservedObject var longWork: LongWork
    @ObservedObject private var activity: Activity

    init(model: LinksModel, longWork: LongWork) {
        self.model = model
        self.longWork = longWork
        activity = model.activity
    }

    var body: some View {
        VStack(spacing: 0) {
            ActivityMessagesView(activity: activity, notice: $model.notice)
            Form {
                router
                Group {
                    switcher
                    order
                }
                .disabled(!model.isInstalled || longWork.isRunning)
            }
            .formStyle(.grouped)
        }
        .confirmationDialog("Remove the link router?", isPresented: $model.isAskingWhetherAnotherBrowserIsTheDefault) {
            Button("Remove Router", role: .destructive) {
                Task { await model.removeAfterTheUserSaidAnotherBrowserIsTheDefault() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("macOS did not say which browser is the default. Check it in System Settings, under Desktop & Dock. "
                + "Only remove the router when another browser is the default there.")
        }
    }

    private var router: some View {
        Section {
            Toggle("Open links with Brave Link Router", isOn: isInstalled)
                .disabled(longWork.isRunning)
                .help(longWork.reasonToWait ?? "")
            LabeledContent("Router", value: model.statusText)
            HStack {
                Text("Default browser")
                Spacer()
                Text(model.defaultBrowserText).foregroundStyle(.secondary)
                Button("Make Default…") {
                    Task { await model.makeDefaultBrowser() }
                }
                .disabled(!model.isInstalled || model.isDefaultBrowser || longWork.isRunning)
                .help("Asks macOS to open links with Brave Link Router")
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
                ForEach(model.defaultProfileChoices, id: \.self) { name in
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
            List(selection: $model.selectedInOrder) {
                ForEach(model.settings.order, id: \.text) { profile in
                    Text(profile.text)
                        .accessibilityAction(named: "Move Up") { move(profile.text, by: -1) }
                        .accessibilityAction(named: "Move Down") { move(profile.text, by: 1) }
                }
                .onMove { offsets, destination in
                    Task { await model.moveProfiles(from: offsets, to: destination) }
                }
            }
            .frame(height: LinksView.rowHeight * CGFloat(max(model.settings.order.count, 1)) + 12)
            HStack {
                Spacer()
                Button("Move Up") { move(model.selectedInOrder, by: -1) }
                    .disabled(!model.canMove(model.selectedInOrder, by: -1))
                    .help("Moves the selected profile one place up")
                Button("Move Down") { move(model.selectedInOrder, by: 1) }
                    .disabled(!model.canMove(model.selectedInOrder, by: 1))
                    .help("Moves the selected profile one place down")
            }
        } header: {
            Text("Order in the switcher")
        } footer: {
            Text("Drag a profile, or select it and use the buttons. The first nine get a number key.")
        }
    }

    private func move(_ name: String?, by step: Int) {
        Task { await model.move(name, by: step) }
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
                set: { name in Task { await model.setDefaultProfile(named: name) } })
    }
}
