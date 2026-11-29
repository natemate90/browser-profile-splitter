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
        differing.count == 1
            ? "1 installed part differs from the one in this app."
            : "\(differing.count) installed parts differ from the ones in this app."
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
