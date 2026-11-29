import SwiftUI

struct ProfilesView: View {
    @ObservedObject var model: ProfilesModel
    let afterChange: () async -> Void
    @State private var selection: ProfileRow.ID?
    @State private var isAdding = false
    @State private var editing: IconEditModel?
    @State private var removal: RemovalModel?

    private var selected: ProfileRow? { model.row(named: selection) }

    var body: some View {
        VStack(spacing: 0) {
            Messages(activity: model.activity, notice: $model.notice)
            if model.rows.isEmpty && model.hasLoaded {
                ContentUnavailableView {
                    Label("No Profiles", systemImage: "person.2")
                } description: {
                    Text("Add a profile to get Brave as an app of its own.")
                } actions: {
                    Button("Add Profile…") { isAdding = true }
                }
            } else {
                List(model.rows, selection: $selection) { row in
                    ProfileRowView(row: row)
                }
                .contextMenu(forSelectionType: ProfileRow.ID.self) { chosen in
                    if let row = model.row(named: chosen.first) { actions(for: row) }
                } primaryAction: { chosen in
                    if let row = model.row(named: chosen.first), row.canOpen { open(row) }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if let selected { actions(for: selected) }
                Button { isAdding = true } label: { Label("Add Profile…", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $isAdding) {
            NewProfileSheet(core: model.core) { added, usedKeptData in
                await model.noteAdded(added, usingKeptData: usedKeptData)
                await afterChange()
            }
        }
        .sheet(item: $editing) { editing in
            IconEditSheet(model: editing, onSaved: afterChange)
        }
        .sheet(item: $removal) { removal in
            RemovalSheet(model: removal, confirmTitle: "Remove", onDone: afterChange)
        }
    }

    @ViewBuilder
    private func actions(for row: ProfileRow) -> some View {
        Button { open(row) } label: { Label("Open", systemImage: "arrow.up.forward.app") }
            .disabled(!row.canOpen)
        Button { editing = IconEditModel(row: row, core: model.core) } label: { Label("Change Icon…", systemImage: "paintpalette") }
            .disabled(!row.canChangeIcon)
        Button { removal = .ofProfile(row.name, core: model.core) } label: { Label("Remove…", systemImage: "trash") }
    }

    private func open(_ row: ProfileRow) {
        Task { await model.open(row.name) }
    }
}
