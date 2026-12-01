import Foundation
import SplitterCore

@MainActor
final class InstalledPartsModel: ObservableObject {
    @Published private(set) var differing: [URL] = []

    let activity: Activity
    private let services: Services

    init(services: Services, longWork: LongWork) {
        self.services = services
        activity = Activity(longWork: longWork)
    }

    var needsUpdate: Bool { !differing.isEmpty }

    var sentence: String {
        "Finish updating the app: "
            + PlainText.counted(differing.count, "helper program needs", "helper programs need") + " replacing."
    }

    func refresh() async {
        let services = services
        let found = await activity.read { try services.installedParts { _ in }.differing(from: services.shipped) }
        if let found { differing = found }
    }

    func update() async {
        let services = services
        _ = await activity.run("Updating the installed parts") { messages, _ in
            try services.installedParts(messages).update(to: services.shipped)
            return true
        }
        await refresh()
    }
}
