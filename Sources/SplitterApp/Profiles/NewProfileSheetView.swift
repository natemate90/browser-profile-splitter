import SplitterCore
import SwiftUI

struct NewProfileSheetView: View {
    @ObservedObject var model: NewProfileModel
    @ObservedObject var longWork: LongWork
    let onAdded: (AddedProfile, _ usedKeptData: Bool) async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("New Profile").font(.headline).padding([.horizontal, .top])
            Form {
                Section("Profile") {
                    TextField("Name", text: $model.name, prompt: Text("Work"))
                    if model.browsers.count > 1 {
                        Picker("Browser", selection: $model.browser) {
                            ForEach(model.browsers, id: \.self) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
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
                IconFieldsView(colour: $model.colour, label: $model.label, usualLabel: model.usualLabel,
                               labelProblem: model.labelProblem)
                Section("Logo, if you want one") {
                    if model.storedLogo == nil {
                        LogoPickerView(model: model.logoPicker)
                    } else {
                        Text("A logo is already stored for this name. It is used.")
                    }
                }
            }
            .formStyle(.grouped)
            .frame(minHeight: 540)
            SheetButtonsView(activity: model.activity, longWork: longWork, confirm: confirm, cancel: { dismiss() })
        }
        .frame(width: 500)
        .task { await model.lookForBrowsers() }
        .task(id: model.name) { await model.checkName() }
    }

    private var confirm: SheetButtonsView.Confirm {
        SheetButtonsView.Confirm(title: "Add Profile", isAllowed: model.canAdd) {
            Task {
                let usesKeptData = model.usesKeptData
                guard let added = await model.add() else { return }
                dismiss()
                await onAdded(added, usesKeptData)
            }
        }
    }
}
