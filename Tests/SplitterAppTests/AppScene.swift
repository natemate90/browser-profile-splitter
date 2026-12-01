import Combine
import Foundation
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
final class AppScene {
    let scene: ProfileScene
    let work: ProfileName
    let longWork = LongWork()
    var updates: ((@escaping MessageSink) -> UpdateService)?
    var beforeProfiles: () -> Void = {}
    var beforeRouter: () -> Void = {}
    var sites: ((StopRequest) -> SiteFetcher)?
    var newerAppVersion: () throws -> String? = { nil }
    let settings: UserDefaults
    private let settingsName = "AppScene-\(UUID().uuidString)"

    init() throws {
        guard let settings = UserDefaults(suiteName: settingsName) else {
            throw Problem("the test settings could not be made.")
        }
        self.settings = settings
        scene = try ProfileScene()
        work = try scene.name("Work")
        try scene.makeBuiltPrograms()
    }

    var locations: Locations { scene.locations }
    var otherBrowser: URL { scene.otherBrowser }

    var services: Services {
        let (scene, beforeProfiles, beforeRouter, sites) = (scene, beforeProfiles, beforeRouter, sites)
        let mac = { () -> Mac in
            var mac = scene.mac
            if let sites { mac.sites = sites }
            return mac
        }
        return Services(
            shipped: scene.shipped, places: StoragePlaces(locations: scene.locations),
            profiles: { messages in
                beforeProfiles()
                return Profiles(mac: mac(), output: Output(sendingTo: messages))
            },
            router: { messages in
                beforeRouter()
                return RouterSetup(mac: mac(), output: Output(sendingTo: messages))
            },
            updates: updates ?? { Updates(mac: mac(), output: Output(sendingTo: $0)) },
            uninstall: { Uninstall(mac: mac(), output: Output(sendingTo: $0)) },
            installedParts: { InstalledParts(mac: mac(), output: Output(sendingTo: $0)) },
            newerAppVersion: newerAppVersion, settings: settings)
    }

    func remove() {
        settings.removePersistentDomain(forName: settingsName)
        scene.remove()
    }

    func makeAnotherBrowserTheDefault() throws {
        try scene.makeApp(at: otherBrowser, identifier: "com.example.browser")
        scene.system.appsOpeningWebLinks = ["http": otherBrowser, "https": otherBrowser]
    }

    func item(named text: String) throws -> ProfileItem {
        let summaries = try scene.profiles.list()
        guard let summary = summaries.first(where: { $0.name.text == text }) else {
            throw Problem("the test profile \(text) is not listed.")
        }
        return ProfileItem(summary: summary)
    }

    func until<Value>(_ values: Published<Value>.Publisher, _ holds: @escaping (Value) -> Bool) async {
        var subscription: AnyCancellable?
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var isDone = false
            subscription = values.sink { value in
                guard !isDone, holds(value) else { return }
                isDone = true
                continuation.resume()
            }
        }
        subscription?.cancel()
    }
}
