import Foundation
import Testing
@testable import SplitterApp
@testable import SplitterCore
@testable import SplitterTestSupport

@MainActor
@Suite struct UpdatesTests {
    let app: AppScene
    let script = ScriptedUpdates.Script()
    let model: UpdatesModel

    init() throws {
        app = try AppScene()
        let (scene, script) = (app.scene, script)
        app.updates = { ScriptedUpdates(script: script, real: Updates(mac: scene.mac), messages: $0) }
        model = UpdatesModel(core: app.core)
    }

    @Test func aMacWithoutBraveSaysSoInPlainWords() async {
        defer { app.remove() }
        await model.refresh()
        #expect(!model.hasBrave && !model.dailyCheckIsOn && model.dailyCheckProblem == nil)
        #expect(model.installedText == "Not fetched yet" && model.latestText == "Not known yet")
        #expect(model.lastCheckText == "Never")
    }

    @Test func theStateShowsTheFetchedBraveTheLatestAndTheLastCheck() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        let status = UpdateStatus(text: "").recording(.failed, "the downloaded Brave was refused.", at: app.scene.now,
                                                      latestVersion: "1.101.6", masterVersion: "159.1.101.5")
        #expect(status.replace(app.locations.updateStatus))
        await model.refresh()
        #expect(model.hasBrave && model.installedText == "Brave 159.1.101.5" && model.latestText == "Brave 1.101.6")
        let when = app.scene.now.formatted(date: .abbreviated, time: .shortened)
        #expect(model.lastCheckText == "\(when). It failed: the downloaded Brave was refused.")
    }

    @Test func anUpdateShowsItsStepItsDownloadAndItsWarningsWhileItRuns() async {
        defer { app.remove() }
        script.waitsUntilStopped = true
        let run = Task { await model.updateNow() }
        #expect(await app.eventually { model.activity.fractionDownloaded == 0.25 })
        #expect(model.activity.isBusy && model.activity.warnings == ["Trying again in 5 seconds."])
        #expect(Activity.runningCount > 0 && model.outcome == nil)
        model.cancel()
        await run.value
        #expect(!model.activity.isBusy && model.activity.fractionDownloaded == nil && model.activity.step == nil)
        #expect(model.activity.problem == "The update was stopped before it finished." && model.outcome == nil)
        #expect(script.checkOnlyAsked == [false])
    }

    @Test func theStepShownIsTheNewestNote() async {
        defer { app.remove() }
        let activity = Activity()
        let run = Task {
            await activity.run { messages, stop in
                messages(.note("First step."))
                messages(.note("Second step."))
                try stop.pause(seconds: 10)
            }
        }
        #expect(await app.eventually { activity.step == "Second step." })
        #expect(await activity.run { _, _ in 1 } == nil)
        #expect(activity.problem == "Something else is still running here. Wait until it has finished.")
        activity.cancel()
        await run.value
        #expect(activity.problem == "It was stopped before it finished." && !activity.isBusy)
    }

    @Test func aFinishedUpdateSaysWhatItDidAndReadsTheStateAgain() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        await model.updateNow()
        #expect(model.outcome == "Brave 159.1.101.5 was fetched and checked. Each profile takes it at its next start.")
        #expect(model.activity.problem == nil && model.hasBrave)
    }

    @Test func checkNowOnlyChecks() async {
        defer { app.remove() }
        script.outcome = .updateAvailable(version: "1.101.6")
        await model.checkNow()
        #expect(script.checkOnlyAsked == [true])
        #expect(model.outcome == "Brave 1.101.6 is available. Click \"Update Now\" to fetch it.")
    }

    @Test func everyEndOfAnUpdateHasItsSentence() {
        defer { app.remove() }
        #expect(UpdatesModel.sentence(for: .nothingToDo(master: "159.1.101.5")) == "Brave 159.1.101.5 is the latest version.")
        #expect(UpdatesModel.sentence(for: .nothingToDo(master: nil)) == "There is nothing to do.")
        #expect(UpdatesModel.sentence(for: .anotherRunIsInProgress) == "Another update is running. Try again in a moment.")
        #expect(UpdatesModel.sentence(for: .failed(.couldNotReachBrave("no answer.")))
            == "Brave could not be reached: no answer.")
    }

    @Test func aFailedUpdateIsShownAsAProblem() async {
        defer { app.remove() }
        script.outcome = .failed(.failed("the downloaded Brave was refused."))
        await model.updateNow()
        #expect(model.activity.problem == "The update failed: the downloaded Brave was refused." && model.outcome == nil)
    }

    @Test func theDailyCheckIsTurnedOnAndOffWithTheProgramsTheAppShips() async {
        defer { app.remove() }
        await model.setDailyCheck(true)
        #expect(model.dailyCheckIsOn && model.notice == UpdatesModel.noticeAfterTurningOn)
        #expect(app.scene.text(of: app.locations.installedPsplit) == "the psplit program")
        #expect(app.scene.system.jobIsLoaded && model.dailyCheck.problem == nil)
        await model.setDailyCheck(false)
        #expect(!model.dailyCheckIsOn && !app.scene.system.jobIsLoaded && !app.scene.exists(app.locations.programs))
        #expect(model.notice == "The daily check is off. The fetched Brave is kept.")
    }

    @Test func aDailyCheckThatMacOSRefusesIsShownAndStaysOff() async {
        defer { app.remove() }
        app.scene.system.refusesToLoad = true
        await model.setDailyCheck(true)
        #expect(!model.dailyCheckIsOn && model.dailyCheck.problem?.hasPrefix("macOS refused to load the daily run.") == true)
        #expect(model.dailyCheckProblem == "The daily check is installed, but macOS has not loaded it. Turn it on again.")
    }
}
