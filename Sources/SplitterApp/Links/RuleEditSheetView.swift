import SplitterCore
import SwiftUI

struct RuleEditSheetView: View {
    @ObservedObject var model: RuleEditModel
    @ObservedObject var longWork: LongWork
    let onSaved: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.title).font(.headline).padding([.horizontal, .top])
            Form {
                site
                profiles
            }
            .formStyle(.grouped)
            .frame(minHeight: 360)
            SheetButtonsView(activity: model.activity, longWork: longWork, confirm: confirm, cancel: { dismiss() })
        }
        .frame(width: 500)
    }

    private var site: some View {
        Section {
            TextField("Site", text: $model.site, prompt: Text("github.com/acme-org"))
            if let problem = model.siteProblem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
        } footer: {
            Text("Type a site, or paste its web address. Subdomains are included. A path is optional.")
        }
    }

    private var profiles: some View {
        Section {
            if model.choices.isEmpty {
                Text("There are no profiles yet. Add a profile first.").foregroundStyle(.secondary)
            }
            ForEach(model.choices, id: \.text) { profile in
                Toggle(model.label(of: profile), isOn: isChosen(profile)).toggleStyle(.checkbox)
            }
        } header: {
            Text("Profiles")
        } footer: {
            Text("The switcher shows them in the order you select them.")
        }
    }

    private func isChosen(_ profile: ProfileName) -> Binding<Bool> {
        Binding(get: { model.chosen.contains(profile) }, set: { model.choose(profile, $0) })
    }

    private var confirm: SheetButtonsView.Confirm {
        SheetButtonsView.Confirm(title: model.buttonTitle, isAllowed: model.canSave) {
            Task {
                let isSaved = await model.save()
                await onSaved()
                if isSaved { dismiss() }
            }
        }
    }
}
