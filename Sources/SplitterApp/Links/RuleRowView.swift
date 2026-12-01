import SwiftUI

struct RuleRowView: View {
    let row: RuleRow
    let choices: [RuleProfileChoice]
    let icons: [ProfileItem.ID: NSImage]
    let canMoveUp: Bool
    let canMoveDown: Bool
    let model: LinksModel
    @State private var isPointerOnSite = false
    @FocusState private var isEditing: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        VStack(alignment: .leading, spacing: RuleLayout.spacing) {
            HStack(spacing: RuleLayout.spacing) {
                handle
                site
                installedProfiles
                removeButton
            }
            ForEach(choices.filter { !$0.isInstalled }, content: toggle)
            if let problem = row.problem { explanation(of: problem) }
        }
        .padding(.vertical, RuleLayout.spacing / 2)
        .contextMenu {
            Button("Move Up") { model.moveRule(row.id, by: -1) }
                .disabled(!canMoveUp)
            Button("Move Down") { model.moveRule(row.id, by: 1) }
                .disabled(!canMoveDown)
        }
        .moveDisabled(!isEnabled || !row.isStored || isPointerOnSite)
        .onDisappear { model.markUnsavedSite(in: row.id) }
    }

    private var handle: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(.secondary)
            .help("Drag to move this rule, or right-click for Move Up and Move Down")
            .accessibilityLabel("Place in the list, \(row.name)")
            .accessibilityAction(named: "Move Up") { model.moveRule(row.id, by: -1) }
            .accessibilityAction(named: "Move Down") { model.moveRule(row.id, by: 1) }
            .accessibilityHidden(!row.isStored)
            .opacity(row.isStored ? 1 : 0)
    }

    private var site: some View {
        TextField(row.isStored ? "Site" : "Site for a new rule", text: typedSite, prompt: Text("github.com/acme-org"))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .frame(minWidth: 120)
            .onHover { isPointerOnSite = $0 }
            .focused($isEditing)
            .onSubmit { model.saveSite(in: row.id) }
            .onChange(of: isEditing) { _, isEditing in
                if !isEditing { model.saveSite(in: row.id) }
            }
            .onExitCommand { model.restoreSite(in: row.id) }
            .accessibilityHint(row.problem ?? "")
            .help(row.site.isEmpty ? "Type a site, or paste its web address" : row.site)
    }

    private var installedProfiles: some View {
        let installed = choices.filter(\.isInstalled)
        let column = GridItem(.fixed(RuleLayout.buttonSize), spacing: RuleLayout.spacing)
        let columns = Array(repeating: column, count: RuleLayout.columns(for: installed.count))
        return LazyVGrid(columns: columns, spacing: RuleLayout.spacing) {
            ForEach(installed, content: toggle)
        }
        .frame(width: RuleLayout.buttonsWidth(for: installed.count))
    }

    private var removeButton: some View {
        Button { model.removeRule(row.id, undoManager: undoManager) } label: {
            Image(systemName: "minus.circle")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Remove \(row.name)")
        .help(row.isStored ? "Remove this rule" : "Clear this row")
        .accessibilityHidden(row.isEmpty)
        .disabled(row.isEmpty)
        .opacity(row.isEmpty ? 0 : 1)
    }

    private func toggle(for choice: RuleProfileChoice) -> some View {
        RuleProfileToggleView(choice: choice, icon: icons[choice.id]) {
            model.toggle(choice.profile, in: row.id)
        }
    }

    private func explanation(of problem: String) -> some View {
        HStack {
            Text(problem)
                .font(.callout)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
            if row.isStored {
                Button("Restore") { model.restoreSite(in: row.id) }
                    .controlSize(.small)
                    .help("Shows the stored site again")
            }
        }
    }

    private var typedSite: Binding<String> {
        Binding(get: { row.site }, set: { model.type($0, in: row.id) })
    }
}
