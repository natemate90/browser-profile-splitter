import Foundation
import SplitterCore

@MainActor
final class LogoPickerModel: ObservableObject {
    @Published var website = ""
    @Published private(set) var logo: Logo?
    @Published private(set) var problem: String?

    let core: Core
    let search = Activity()

    init(core: Core) {
        self.core = core
    }

    var canSearchWebsite: Bool {
        !website.trimmingCharacters(in: .whitespaces).isEmpty && !search.isBusy
    }

    func useFile(_ chosen: Result<URL, Error>) async {
        switch chosen {
        case .success(let file): await find(file.path)
        case .failure(let error): problem = "That cannot be used. \(PlainText.sentence(error))"
        }
    }

    func searchWebsite() async {
        await find(website.trimmingCharacters(in: .whitespaces))
    }

    func cancelSearch() {
        search.cancel()
    }

    func forget() {
        logo = nil
        problem = nil
    }

    private func find(_ source: String) async {
        let core = core
        forget()
        let outcome = await search.run { messages, stop in try core.profiles(messages).findLogo(source, stop: stop) }
        switch outcome {
        case .found(let found)?:
            logo = found
        case .nothingSuitable(let reason)?:
            problem = "No logo was found. \(PlainText.sentence(reason))"
        case nil:
            problem = search.problem.map { "That cannot be used. \($0)" }
            search.problem = nil
        }
    }
}
