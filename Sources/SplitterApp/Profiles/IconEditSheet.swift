import SwiftUI

struct IconEditSheet: View {
    @ObservedObject var model: IconEditModel
    @ObservedObject private var logoPicker: LogoPickerModel
    private let onSaved: () async -> Void
    @Environment(\.dismiss) private var dismiss

    init(model: IconEditModel, onSaved: @escaping () async -> Void) {
        self.model = model
        logoPicker = model.logoPicker
        self.onSaved = onSaved
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Icon of Brave \(model.profile.text)").font(.headline).padding([.horizontal, .top])
            Form {
                IconFields(colour: $model.colour, label: $model.label, usualLabel: "", labelProblem: model.labelProblem)
                Section("Logo") {
                    if model.hasLogo && logoPicker.logo == nil {
                        Toggle("Remove the logo it has now", isOn: $model.removesLogo)
                    }
                    LogoPicker(model: logoPicker)
                }
                if model.isRunning {
                    Section {
                        Text("Brave \(model.profile.text) is open. Its icon can only change while it is closed.")
                    }
                }
            }
            .formStyle(.grouped)
            SheetButtons(activity: model.activity,
                         confirmTitle: model.isRunning ? "Quit and Reopen \(model.profile.text)" : "Save",
                         canConfirm: model.canSave, cancel: { dismiss() }, confirm: save)
        }
        .frame(width: 500)
    }

    private func save() {
        Task {
            let isSaved = model.isRunning ? await model.quitSaveAndReopen() : await model.save()
            await onSaved()
            if isSaved { dismiss() }
        }
    }
}
