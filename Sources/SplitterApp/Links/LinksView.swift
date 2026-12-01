import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LinksView: View {
    static let rowHeight: CGFloat = 28
    static let mostRulesInView = 10

    @ObservedObject var model: LinksModel
    @ObservedObject var longWork: LongWork
    @ObservedObject private var activity: Activity
    @State private var isChoosingRulesToImport = false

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
                    rules
                }
                .disabled(!model.isInstalled || longWork.isRunning)
            }
            .formStyle(.grouped)
        }
        .sheet(item: $model.ruleEdit) { ruleEdit in
            RuleEditSheetView(model: ruleEdit, longWork: longWork, onSaved: model.refresh)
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
            } else if model.settings.rules.isEmpty {
                Text("No rules yet. Add one to open a site in the profiles you choose.").foregroundStyle(.secondary)
            }
            if !model.settings.rules.isEmpty { ruleList }
            Group {
                ruleButtons
                ruleFileButtons
            }
            .disabled(model.settings.rulesProblem != nil)
        } header: {
            Text("Rules")
        } footer: {
            Text("The first matching rule wins. A rule with one profile skips the switcher. A rule with several "
                + "profiles shows only those. Missing profiles are left out.")
        }
    }

    private var ruleList: some View {
        List(selection: $model.selectedRule) {
            ForEach(Array(model.settings.rules.enumerated()), id: \.offset) { position, rule in
                LabeledContent(rule.site.text,
                               value: rule.profiles.map { model.settings.label(of: $0) }.joined(separator: ", "))
                    .accessibilityAction(named: "Move Up") { moveRule(at: position, by: -1) }
                    .accessibilityAction(named: "Move Down") { moveRule(at: position, by: 1) }
            }
            .onMove { offsets, destination in
                Task { await model.moveRules(from: offsets, to: destination) }
            }
        }
        .frame(height: LinksView.ruleListHeight(for: model.settings.rules.count))
    }

    static func ruleListHeight(for count: Int) -> CGFloat {
        rowHeight * CGFloat(min(count, mostRulesInView)) + 12
    }

    private var ruleButtons: some View {
        HStack {
            Button("Add…", action: model.startAddingRule)
                .help("Adds a rule at the end of the list")
            Button("Edit…") { model.startEditingRule(at: model.selectedRule) }
                .disabled(model.selectedRule == nil)
                .help("Changes the selected rule")
            Button("Remove") {
                Task { await model.removeRule(at: model.selectedRule) }
            }
            .disabled(model.selectedRule == nil)
            .help("Removes the selected rule")
            Spacer()
            Button("Move Up") { moveRule(at: model.selectedRule, by: -1) }
                .disabled(!model.canMoveRule(at: model.selectedRule, by: -1))
                .help("Moves the selected rule one place up")
            Button("Move Down") { moveRule(at: model.selectedRule, by: 1) }
                .disabled(!model.canMoveRule(at: model.selectedRule, by: 1))
                .help("Moves the selected rule one place down")
        }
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

    private func moveRule(at position: Int?, by step: Int) {
        Task { await model.moveRule(at: position, by: step) }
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
