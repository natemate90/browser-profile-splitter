import SwiftUI
import UniformTypeIdentifiers

struct LogoPickerView: View {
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
                HStack {
                    Text("New logo")
                    Spacer()
                    Text(logo.note).foregroundStyle(.secondary)
                    Button("Remove", action: model.forget)
                }
            } else if search.isBusy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(search.step ?? "Looking for a logo…").foregroundStyle(.secondary).lineLimit(2)
                    Spacer()
                    Button("Stop", action: model.stopSearch)
                }
            } else {
                HStack {
                    Text("From a file")
                    Spacer()
                    Button("Choose PNG or SVG File…") { isChoosingFile = true }
                }
                HStack {
                    TextField("From a website", text: $model.website, prompt: Text("example.com"))
                        .onSubmit(searchWebsite)
                    Button("Find Logo", action: searchWebsite).disabled(!model.canSearchWebsite)
                }
            }
            if let problem = search.problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.png, .svg]) { chosen in
            Task { await model.useFile(chosen) }
        }
        .onDisappear(perform: model.stopSearch)
    }

    private func searchWebsite() {
        guard model.canSearchWebsite else { return }
        Task { await model.searchWebsite() }
    }
}
