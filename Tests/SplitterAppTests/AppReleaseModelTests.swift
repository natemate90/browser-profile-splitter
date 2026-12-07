import Foundation
import Testing
@testable import SplitterApp

@MainActor
@Suite struct AppReleaseModelTests {
    let app: AppScene

    init() throws {
        app = try AppScene()
    }

    @Test func theDailyCheckIsOnAtFirstAndTheToggleTurnsItOff() {
        defer { app.remove() }
        let model = AppReleaseModel(services: app.services)
        #expect(model.checksDaily)
        model.setChecksDaily(false)
        #expect(!model.checksDaily && !app.appUpdater.checksDaily)
        #expect(!AppReleaseModel(services: app.services).checksDaily)
    }

    @Test func checkNowAsksTheUpdaterAndIsDisabledWhileItCannotCheck() {
        defer { app.remove() }
        let model = AppReleaseModel(services: app.services)
        #expect(model.canCheck)
        model.checkNow()
        #expect(app.appUpdater.checksAsked == 1)
        app.appUpdater.checkIsPossible.send(false)
        #expect(!model.canCheck)
    }

    @Test func anOldSettingOfOffTurnsTheDailyCheckOffOnceAndIsDeleted() {
        defer { app.remove() }
        app.settings.set(false, forKey: AppReleaseModel.oldSettingName)
        let model = AppReleaseModel(services: app.services)
        #expect(!model.checksDaily && !app.appUpdater.checksDaily)
        #expect(app.settings.object(forKey: AppReleaseModel.oldSettingName) == nil)

        model.setChecksDaily(true)
        #expect(AppReleaseModel(services: app.services).checksDaily)
    }

    @Test func anOldSettingOfOnLeavesTheDailyCheckOnAndIsDeleted() {
        defer { app.remove() }
        app.settings.set(true, forKey: AppReleaseModel.oldSettingName)
        let model = AppReleaseModel(services: app.services)
        #expect(model.checksDaily && app.settings.object(forKey: AppReleaseModel.oldSettingName) == nil)
    }
}
