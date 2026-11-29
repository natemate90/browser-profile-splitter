import Foundation
import SplitterCore

@MainActor
final class InstalledPartsModel: ObservableObject {
    struct Found: Equatable {
        var programs: [URL] = []
        var launchers: [URL] = []
        var router: [URL] = []

        var all: [URL] { programs + launchers + router }
    }

    @Published private(set) var differing = Found()

    let core: Core
    let activity = Activity()

    init(core: Core) {
        self.core = core
    }

    var needsUpdate: Bool { !differing.all.isEmpty }

    func refresh() async {
        let core = core
        let result = await Background.result { try InstalledPartsModel.partsThatDiffer(in: core) }
        switch result {
        case .success(let found): differing = found
        case .failure(let error): activity.problem = PlainText.sentence(error)
        }
    }

    func update() async {
        let (core, found) = (core, differing)
        _ = await activity.run { messages, _ in
            if !found.programs.isEmpty {
                _ = try core.updates(messages).turnOn(installing: core.shipped)
            } else if !found.launchers.isEmpty {
                _ = try core.profiles(messages).renewLaunchers(with: core.shipped.launcher)
            }
            if !found.router.isEmpty {
                _ = try core.router(messages).turnOn(installing: core.shipped.linkRouter)
            }
        }
        await refresh()
    }

    private static func partsThatDiffer(in core: Core) throws -> Found {
        let updates = try core.updates { _ in }.state(comparedWith: core.shipped)
        let router = try core.router { _ in }.state(comparedWith: core.shipped.linkRouter)
        let hasDailyCheck = updates.jobIsLoaded || updates.installedUpdater != nil
        return Found(programs: hasDailyCheck ? updates.installedProgramsThatDiffer : [],
                     launchers: updates.launchersThatDiffer,
                     router: router.differsFromShipped ? [router.app] : [])
    }
}
