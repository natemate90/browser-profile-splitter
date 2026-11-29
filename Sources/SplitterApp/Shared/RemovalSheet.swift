import SwiftUI

struct RemovalSheet: View {
    @ObservedObject var model: RemovalModel
    let confirmTitle: String
    let onDone: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.title).font(.headline).padding([.horizontal, .top])
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if model.isDone {
                        ForEach(model.summary, id: \.self) { Text($0) }
                    } else {
                        ForEach(model.groups) { group in
                            Text(group.title).font(.subheadline.bold()).padding(.top, 8)
                            ForEach(group.lines, id: \.self) { Text($0).font(.callout) }
                        }
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
            }
            .frame(height: 280)
            if !model.isDone { choices }
            SheetButtons(activity: model.activity, cancelTitle: model.isDone ? "Close" : "Cancel",
                         confirmTitle: model.isDone ? nil : confirmTitle, canConfirm: model.canRemove,
                         cancel: close, confirm: remove)
        }
        .frame(width: 580)
        .task { await model.load() }
        .confirmationDialog("Delete the profile data?", isPresented: $model.isAskingToDeleteData) {
            Button("Delete Data", role: .destructive, action: removeWithData)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Logins, history and bookmarks of the listed profiles go to the Trash. What the Trash does not take "
                + "is deleted for good. Nothing brings the data back once the Trash is empty.")
        }
    }

    @ViewBuilder
    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.hasDataToDelete {
                Toggle("Also delete the profile data", isOn: deletesData)
                Text("It holds logins, history and bookmarks. It is kept unless you turn this on.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if model.plan?.needsWordThatAnotherBrowserIsTheDefault == true {
                Toggle("Another browser is my default browser", isOn: $model.userSaysAnotherBrowserIsTheDefault)
                Text("macOS did not say which browser is the default. Check it in System Settings, under Desktop & Dock.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding([.horizontal, .top])
    }

    private var deletesData: Binding<Bool> {
        Binding(get: { model.deletesData }, set: { wanted in Task { await model.load(deletingData: wanted) } })
    }

    private func close() {
        let isDone = model.isDone
        dismiss()
        if isDone { Task { await onDone() } }
    }

    private func remove() {
        Task { await model.remove() }
    }

    private func removeWithData() {
        Task { await model.removeAfterTheUserConfirmedDeletingTheData() }
    }
}
