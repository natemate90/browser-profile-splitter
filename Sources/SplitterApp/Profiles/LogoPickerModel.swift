import Foundation
import SplitterCore

@MainActor
final class LogoPickerModel: ObservableObject {
    @Published var website = ""
    @Published private(set) var logo: Logo?

    let search = Activity()
    private let services: Services

    init(services: Services) {
        self.services = services
    }

    var canSearchWebsite: Bool {
        !website.trimmingCharacters(in: .whitespaces).isEmpty && !search.isBusy
    }

    func useFile(_ chosen: Result<URL, Error>) async {
        switch chosen {
        case .success(let file): await find(file.path)
        case .failure(let error): search.refuse(LogoPickerModel.unusable(error))
        }
    }

    func searchWebsite() async {
        await find(website.trimmingCharacters(in: .whitespaces))
    }

    func stopSearch() {
        search.stopWork()
    }

    func forget() {
        logo = nil
        search.dismissProblem()
    }

    private func find(_ source: String) async {
        let services = services
        logo = nil
        logo = await search.run("Looking for a logo") { messages, stop in
            try LogoPickerModel.logo(from: source, with: services.profiles(messages), stop)
        }
    }

    private nonisolated static func logo(from source: String, with profiles: Profiles, _ stop: StopRequest) throws -> Logo {
        let outcome: LogoSearchOutcome
        do {
            outcome = try profiles.findLogo(source, stop: stop)
        } catch {
            throw PlainProblem(unusable(error))
        }
        switch outcome {
        case .found(let logo): return logo
        case .nothingSuitable(let reason): throw PlainProblem("No logo was found. \(PlainText.sentence(reason))")
        }
    }

    private nonisolated static func unusable(_ error: Error) -> String {
        "That cannot be used. \(PlainText.sentence(error))"
    }
}
