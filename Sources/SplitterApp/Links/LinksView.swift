import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LinksView: View {
    static let rowHeight: CGFloat = 28

    @ObservedObject var model: LinksModel
    @ObservedObject var profiles: ProfilesModel
    @ObservedObject var longWork: LongWork
    @ObservedObject private var activity: Activity
    @State private var isChoosingRulesToImport = false

    init(model: LinksModel, profiles: ProfilesModel, longWork: LongWork) {
        self.model = model
        self.profiles = profiles
        self.longWork = longWork
        activity = model.activity
    }

    var body: some View {
        VStack(spacing: 0) {
            ActivityMessagesView(activity: activity, notice: $model.notice)
            ActivityMessagesView(activity: model.rulesActivity)
            Form {
                router
                Group {
                    switcher
                    order
                }
                .disabled(!model.isInstalled || longWork.isRunning)
                rules
            }
            .formStyle(.grouped)
        }
        .fileImporter(isPresented: $isChoosingRulesToImport, allowedContentTypes: [.commaSeparatedText]) { chosen in
            Task { await model.importRules(from: chosen) }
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
            Toggle(isOn: isInstalled) {
                Text("Install Brave Link Router")
                Text("This small app opens the links you click in your Brave profiles. It only does this once it is "
                    + "your default browser. To remove it, first choose another default browser, then turn this off. "
                    + "Your link settings and rules are kept.")
            }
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

    private var rules: some View {
        Section {
            if let problem = model.settings.rulesProblem {
                Text(problem).font(.callout).foregroundStyle(.red)
            } else if model.settings.ruleProfiles.isEmpty {
                Text("There are no profiles yet. Add a profile first.").foregroundStyle(.secondary)
            } else if model.settings.rules.isEmpty {
                Text("No rules yet. Type a site and click a profile to add one.").foregroundStyle(.secondary)
            }
            ruleList
            ruleFileButtons.disabled(!model.canChangeRules)
        } header: {
            Text("Rules")
        } footer: {
            Text("Type a new rule in the empty row at the bottom. A site is saved when you press Return, leave its "
                + "field or click a profile. Numbers show the order in the switcher. The first matching rule wins. "
                + "A rule with one profile skips the switcher. A rule with several profiles shows only those. "
                + "Missing profiles are left out.")
        }
    }

    private var ruleList: some View {
        List {
            ForEach(model.rows.all) { row in
                RuleRowView(row: row, choices: model.choices(for: row), icons: profiles.icons,
                            canMoveUp: model.canMoveUp(row), canMoveDown: model.canMoveDown(row), model: model)
                    .disabled(!model.canChangeRules)
                    .moveDisabled(!model.canChangeRules || !row.isStored)
            }
            .onMove { offsets, destination in model.moveRules(from: offsets, to: destination) }
        }
        .frame(height: RuleLayout.listHeight(rows: model.rows.all.count,
                                             profiles: model.settings.ruleProfiles.count))
    }

    private var ruleFileButtons: some View {
        HStack {
            Text("Rules as a CSV file")
            Spacer()
            Button("Import…") { isChoosingRulesToImport = true }
                .help("Adds the rules in a CSV file at the end of the list")
            Button("Export…", action: exportRules)
                .disabled(model.settings.rules.isEmpty)
                .help("Saves all rules in a CSV file, for example for Numbers or Excel")
        }
    }

    private func exportRules() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Link rules"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        Task { await model.exportRules(to: file) }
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
