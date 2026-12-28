import SplitterCore
import SwiftUI

struct ProfilesView: View {
    static let timeBetweenLooks = Duration.seconds(3)

    @ObservedObject var model: ProfilesModel
    @ObservedObject var longWork: LongWork
    let onAdded: (AddedProfile, _ usedKeptData: Bool) async -> Void
    let afterChange: () async -> Void

    var body: some View {
        VStack(spacing: 0) {
            ActivityMessagesView(activity: model.activity, notice: $model.notice)
            if model.items.isEmpty && model.hasLoaded {
                ContentUnavailableView {
                    Label("No Profiles", systemImage: "person.2")
                } description: {
                    Text("Add a profile to get Brave or Chrome as an app of its own.")
                } actions: {
                    Button("New Profile…", action: model.startAdding)
                }
            } else {
                List(model.items, selection: $model.selection) { item in
                    ProfileRowView(item: item, icon: model.icons[item.id], isOnSelection: model.selection == item.id,
                                   reasonToWait: longWork.reasonToWait, repair: { repair(item) }, update: { update(item) },
                                   restart: { restart(item) })
                }
                .contextMenu(forSelectionType: ProfileItem.ID.self) { chosen in
                    if let item = model.item(named: chosen.first) { actions(for: item) }
                } primaryAction: { chosen in
                    if let item = model.item(named: chosen.first) { open(item) }
                }
                .onDeleteCommand {
                    if let selected = model.selected { model.startRemoving(selected) }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if let selected = model.selected { actions(for: selected) }
                Button(action: model.startAdding) { Label("New Profile…", systemImage: "plus") }
                    .help("Add a profile")
            }
        }
        .sheet(item: $model.newProfile) { newProfile in
            NewProfileSheetView(model: newProfile, longWork: longWork, onAdded: onAdded)
        }
        .sheet(item: $model.iconEdit) { iconEdit in
            IconEditSheetView(model: iconEdit, longWork: longWork, onSaved: afterChange)
        }
        .sheet(item: $model.removal) { removal in
            RemovalSheetView(model: removal, longWork: longWork, onDone: afterChange)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: ProfilesView.timeBetweenLooks)
                await model.refresh()
            }
        }
    }

    @ViewBuilder
    private func actions(for item: ProfileItem) -> some View {
        Button { open(item) } label: { Label("Open", systemImage: "arrow.up.forward.app") }
            .disabled(!item.canOpen || longWork.isRunning)
            .help(longWork.reasonToWait ?? "Open \(item.title)")
        Button { model.startChangingIcon(of: item) } label: { Label("Change Icon…", systemImage: "paintpalette") }
            .disabled(!item.canChangeIcon)
            .help("Change the colour, the label or the logo")
        Button { repair(item) } label: { Label("Repair", systemImage: "wrench.and.screwdriver") }
            .disabled(!item.canRepair || longWork.isRunning)
            .help(longWork.reasonToWait ?? item.repairHelp)
        Button { model.startRemoving(item) } label: { Label("Remove…", systemImage: "trash") }
            .help("Remove \(item.title)")
    }

    private func open(_ item: ProfileItem) {
        Task { await model.open(item) }
    }

    private func update(_ item: ProfileItem) {
        Task { await model.update(item) }
    }

    private func restart(_ item: ProfileItem) {
        Task { await model.restart(item) }
    }

    private func repair(_ item: ProfileItem) {
        Task { await model.repair(item) }
    }
}
