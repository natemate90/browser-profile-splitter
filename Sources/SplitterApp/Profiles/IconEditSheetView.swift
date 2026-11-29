import SwiftUI

struct IconEditSheetView: View {
    @ObservedObject var model: IconEditModel
    @ObservedObject var longWork: LongWork
    @ObservedObject private var logoPicker: LogoPickerModel
    private let onSaved: () async -> Void
    @Environment(\.dismiss) private var dismiss

    init(model: IconEditModel, longWork: LongWork, onSaved: @escaping () async -> Void) {
        self.model = model
        self.longWork = longWork
        logoPicker = model.logoPicker
        self.onSaved = onSaved
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.title).font(.headline).padding([.horizontal, .top])
            Form {
                IconFieldsView(colour: $model.colour, label: $model.label, usualLabel: "",
                               labelProblem: model.labelProblem)
                Section("Logo") {
                    if model.hasLogo && logoPicker.logo == nil {
                        Toggle("Remove the logo it has now", isOn: $model.removesLogo)
                    }
                    LogoPickerView(model: logoPicker)
                }
                if model.isRunning {
                    Section {
                        Text("Brave \(model.profile.text) is open. Its icon can only change while it is closed.")
                    }
                }
            }
            .formStyle(.grouped)
            .frame(minHeight: 400)
            SheetButtonsView(activity: model.activity, longWork: longWork, confirm: confirm, cancel: { dismiss() })
        }
        .frame(width: 500)
    }

    private var confirm: SheetButtonsView.Confirm {
        SheetButtonsView.Confirm(title: model.buttonTitle, isAllowed: model.canSave) {
            Task {
                let isSaved = model.isRunning ? await model.quitSaveAndReopen() : await model.save()
                await onSaved()
                if isSaved { dismiss() }
            }
        }
    }
}
