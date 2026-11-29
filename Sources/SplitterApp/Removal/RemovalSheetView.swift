import SwiftUI

struct RemovalSheetView: View {
    static let timeBetweenLooks = Duration.seconds(2)

    @ObservedObject var model: RemovalModel
    @ObservedObject var longWork: LongWork
    let onDone: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.title).font(.headline).padding([.horizontal, .top])
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if model.isDone {
                        ForEach(model.summary, id: \.self) { Text($0) }
                    } else if model.plan == nil {
                        Text("Making the list…").foregroundStyle(.secondary)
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
            SheetButtonsView(activity: model.activity, longWork: longWork, cancelTitle: model.isDone ? "Close" : "Cancel",
                             confirm: model.isDone ? nil : confirm, cancel: close)
        }
        .frame(width: 580)
        .task { await model.showPlan() }
        .task(id: model.isStopped) {
            while model.isStopped && !Task.isCancelled {
                try? await Task.sleep(for: RemovalSheetView.timeBetweenLooks)
                await model.lookAgainWhileStopped()
            }
        }
    }

    private var confirm: SheetButtonsView.Confirm {
        SheetButtonsView.Confirm(title: model.buttonTitle, isDestructive: true, isAllowed: model.canRemove) {
            Task { await model.remove() }
        }
    }

    @ViewBuilder
    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.offersToDeleteData {
                Toggle(model.subject == .everything
                    ? "Also delete the profile data and the link settings" : "Also delete the profile data",
                    isOn: deletesData)
                Text(model.subject == .everything
                    ? "It holds logins, history and bookmarks. It is kept unless you turn this on, and so are the "
                        + "link settings."
                    : "It holds logins, history and bookmarks. It is kept unless you turn this on.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if model.plan?.deletesData == true {
                TextField("Type \"\(RemovalModel.wordThatDeletesData)\" to delete the data", text: $model.typedWord)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Type \"\(RemovalModel.wordThatDeletesData)\" to delete the data")
                    .autocorrectionDisabled()
                Text("The data goes to the Trash. What the Trash does not take is deleted for good. "
                    + "Nothing brings it back once the Trash is empty.")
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
        Binding(get: { model.wantsToDeleteData }, set: { wanted in Task { await model.showPlan(deletingData: wanted) } })
    }

    private func close() {
        let isDone = model.isDone
        dismiss()
        if isDone { Task { await onDone() } }
    }
}
