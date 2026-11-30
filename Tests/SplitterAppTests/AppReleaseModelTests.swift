import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore

@MainActor
@Suite struct AppReleaseModelTests {
    let app: AppScene

    init() throws {
        app = try AppScene()
    }

    @Test func theCheckIsOnAtFirstAndShowsANewerVersion() async {
        defer { app.remove() }
        app.newerAppVersion = { "9.0.0" }
        let model = AppReleaseModel(services: app.services)
        await model.check()
        #expect(model.isOn && model.newerVersion == "9.0.0" && model.problem == nil)
    }

    @Test func turningItOffHidesTheVersionIsRememberedAndAsksNothing() async {
        defer { app.remove() }
        app.newerAppVersion = { "9.0.0" }
        let model = AppReleaseModel(services: app.services)
        await model.check()
        await model.setOn(false)
        #expect(!model.isOn && model.newerVersion == nil)

        app.newerAppVersion = {
            Issue.record("GitHub was asked while the check is off.")
            return nil
        }
        let nextStart = AppReleaseModel(services: app.services)
        await nextStart.check()
        #expect(!nextStart.isOn)
    }

    @Test func turningItOnAsksAtOnceAndShowsAFailure() async {
        defer { app.remove() }
        app.newerAppVersion = { throw Problem("the check failed.") }
        let model = AppReleaseModel(services: app.services)
        await model.setOn(false)
        #expect(model.problem == nil)
        await model.setOn(true)
        #expect(model.isOn && model.newerVersion == nil && model.problem == "The check failed.")
    }
}
