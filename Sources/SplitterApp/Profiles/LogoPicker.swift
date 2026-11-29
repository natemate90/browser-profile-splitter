import SwiftUI
import UniformTypeIdentifiers

struct LogoPicker: View {
    @ObservedObject var model: LogoPickerModel
    @ObservedObject private var search: Activity
    @State private var isChoosingFile = false

    init(model: LogoPickerModel) {
        self.model = model
        search = model.search
    }

    var body: some View {
        Group {
            if let logo = model.logo {
                LabeledContent("New logo") {
                    Text(logo.note)
                    Button("Remove") { model.forget() }
                }
            } else if search.isBusy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(search.step ?? "Looking for a logo…").foregroundStyle(.secondary).lineLimit(2)
                    Spacer()
                    Button("Stop") { model.cancelSearch() }
                }
            } else {
                LabeledContent("From a file") {
                    Button("Choose PNG File…") { isChoosingFile = true }
                }
                TextField("From a website", text: $model.website, prompt: Text("example.com"))
                    .onSubmit(searchWebsite)
                LabeledContent("") {
                    Button("Find Logo", action: searchWebsite).disabled(!model.canSearchWebsite)
                }
            }
            if let problem = model.problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.png]) { chosen in
            Task { await model.useFile(chosen) }
        }
        .onDisappear(perform: model.cancelSearch)
    }

    private func searchWebsite() {
        guard model.canSearchWebsite else { return }
        Task { await model.searchWebsite() }
    }
}
