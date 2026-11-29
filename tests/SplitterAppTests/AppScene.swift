import Foundation
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
final class AppScene {
    let scene: ProfileScene
    let work: ProfileName
    var updates: ((@escaping MessageSink) -> UpdateService)?

    init() throws {
        scene = try ProfileScene()
        work = try scene.name("Work")
        try scene.makeBuiltPrograms()
    }

    var locations: Locations { scene.locations }
    var otherBrowser: URL { scene.otherBrowser }

    var core: Core {
        let scene = scene
        return Core(shipped: scene.shipped,
                    profiles: { Profiles(mac: scene.mac, output: Output(sendingTo: $0)) },
                    router: { RouterSetup(mac: scene.mac, output: Output(sendingTo: $0)) },
                    updates: updates ?? { Updates(mac: scene.mac, output: Output(sendingTo: $0)) },
                    uninstall: { Uninstall(mac: scene.mac, output: Output(sendingTo: $0)) })
    }

    func remove() {
        scene.remove()
    }

    func makeAnotherBrowserTheDefault() throws {
        try scene.makeApp(at: otherBrowser, identifier: "com.example.browser")
        scene.system.appsOpeningWebLinks = ["http": otherBrowser, "https": otherBrowser]
    }

    func row(named text: String) throws -> ProfileRow {
        let summaries = try scene.profiles.list()
        guard let summary = summaries.first(where: { $0.name.text == text }) else {
            throw Problem("the test profile \(text) is not listed.")
        }
        return ProfileRow(summary: summary)
    }

    func eventually(_ holds: () -> Bool) async -> Bool {
        for _ in 0..<400 where !holds() {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        return holds()
    }
}
