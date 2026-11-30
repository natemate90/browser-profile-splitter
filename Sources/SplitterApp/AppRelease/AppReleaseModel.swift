import Foundation

@MainActor
final class AppReleaseModel: ObservableObject {
    static let settingName = "ChecksForNewAppVersion"

    @Published private(set) var isOn: Bool
    @Published private(set) var newerVersion: String?
    @Published private(set) var problem: String?

    private let services: Services

    init(services: Services) {
        self.services = services
        isOn = services.settings.object(forKey: AppReleaseModel.settingName) as? Bool ?? true
    }

    func setOn(_ wanted: Bool) async {
        isOn = wanted
        services.settings.set(wanted, forKey: AppReleaseModel.settingName)
        newerVersion = nil
        problem = nil
        await check()
    }

    func check() async {
        guard isOn else { return }
        do {
            let found = try await Blocking.run(services.newerAppVersion)
            guard isOn else { return }
            newerVersion = found
            problem = nil
        } catch {
            guard isOn else { return }
            problem = PlainText.sentence(error)
        }
    }
}
