import SplitterCore
import SwiftUI

struct NewProfileSheet: View {
    @StateObject private var model: NewProfileModel
    private let onAdded: (AddedProfile, _ usedKeptData: Bool) async -> Void
    @Environment(\.dismiss) private var dismiss

    init(core: Core, onAdded: @escaping (AddedProfile, _ usedKeptData: Bool) async -> Void) {
        _model = StateObject(wrappedValue: NewProfileModel(core: core))
        self.onAdded = onAdded
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Profile") {
                    TextField("Name", text: $model.name, prompt: Text("Work"))
                    if let problem = model.nameProblem {
                        Text(problem).font(.callout).foregroundStyle(.red)
                    }
                    if let kept = model.keptData {
                        Toggle("Use the data that is still there", isOn: $model.usesKeptData)
                        Text("Data of an earlier profile with this name is at \(PlainText.path(kept)). Nothing in it "
                            + "is changed. Turn this on to use it, or choose another name.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                IconFields(colour: $model.colour, label: $model.label, usualLabel: model.usualLabel,
                           labelProblem: model.labelProblem)
                Section("Logo, if you want one") {
                    if model.storedLogo == nil {
                        LogoPicker(model: model.logoPicker)
                    } else {
                        Text("A logo is already stored for this name. It is used.")
                    }
                }
            }
            .formStyle(.grouped)
            SheetButtons(activity: model.activity, confirmTitle: "Add Profile", canConfirm: model.canAdd,
                         cancel: { dismiss() }, confirm: add)
        }
        .frame(width: 500)
        .task(id: model.name) { await model.checkName() }
    }

    private func add() {
        Task {
            let usesKeptData = model.usesKeptData
            guard let added = await model.add() else { return }
            dismiss()
            await onAdded(added, usesKeptData)
        }
    }
}
