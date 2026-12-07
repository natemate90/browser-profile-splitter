import Combine
import Foundation

@MainActor
final class AppReleaseModel: ObservableObject {
    static let feedAddress = "https://github.com/natemate90/browser-profile-splitter/releases/latest/download/appcast.xml"
    static let oldSettingName = "ChecksForNewAppVersion"

    @Published private(set) var checksDaily: Bool
    @Published private(set) var canCheck = false

    private let updater: AppUpdater

    init(services: Services) {
        updater = services.appUpdater
        AppReleaseModel.carryOverOldSetting(from: services.settings, to: updater)
        checksDaily = updater.checksDaily
        updater.canCheck.assign(to: &$canCheck)
    }

    func setChecksDaily(_ wanted: Bool) {
        updater.checksDaily = wanted
        checksDaily = updater.checksDaily
    }

    func checkNow() {
        updater.checkNow()
    }

    private static func carryOverOldSetting(from settings: UserDefaults, to updater: AppUpdater) {
        guard let wasOn = settings.object(forKey: oldSettingName) as? Bool else { return }
        if !wasOn { updater.checksDaily = false }
        settings.removeObject(forKey: oldSettingName)
    }
}
