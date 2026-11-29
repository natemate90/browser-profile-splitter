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
        model = UpdatesModel(services: app.services, longWork: app.longWork)
    }

    @Test func aMacWithoutBraveSaysSoInPlainWords() async {
        defer { app.remove() }
        await model.refresh()
        #expect(!model.hasBrave && !model.dailyCheckIsOn && model.dailyCheckProblem == nil)
        #expect(model.fetchedText == "Not fetched yet" && model.fetchedDetail.isEmpty)
        #expect(model.latestText == "Not known yet" && model.lastCheckText == "Never")
    }

    @Test func theFetchedAndTheLatestBraveAreShownInTheSameShortForm() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        let status = UpdateStatus(text: "").recording(.failed, "the downloaded Brave was refused.", at: app.scene.now,
                                                      latestVersion: "1.101.6", masterVersion: "159.1.101.5")
        #expect(status.replace(app.locations.updateStatus))
        await model.refresh()
        #expect(model.hasBrave && model.fetchedText == "Brave 1.101.5" && model.latestText == "Brave 1.101.6")
        #expect(model.fetchedDetail == "App version 159.1.101.5")
        let when = app.scene.now.formatted(date: .abbreviated, time: .shortened)
        #expect(model.lastCheckText == "\(when). It failed: the downloaded Brave was refused.")
    }

    @Test func anUpdateShowsItsStepItsDownloadAndItsWarningsWhileItRuns() async {
        defer { app.remove() }
        script.waitsUntilStopped = true
        let run = Task { await model.updateNow() }
        await app.until(model.activity.$warnings) { $0 == ["Trying again in 5 seconds."] }
        #expect(model.activity.isBusy && model.activity.fractionDownloaded == 0.25)
        #expect(app.longWork.running == "Updating Brave" && model.outcome == nil)
        model.stop()
        await run.value
        #expect(!model.activity.isBusy && model.activity.fractionDownloaded == nil && model.activity.step == nil)
        #expect(model.activity.problem == nil && model.outcome == UpdatesModel.stopped && !app.longWork.isRunning)
        #expect(script.checkOnlyAsked == [false])
    }

    @Test func nothingElseStartsWhileAnUpdateRuns() async throws {
        defer { app.remove() }
        script.waitsUntilStopped = true
        let links = LinksModel(services: app.services, longWork: app.longWork)
        let run = Task { await model.updateNow() }
        await script.started.wait()
        #expect(app.longWork.running == "Updating Brave")
        await model.setDailyCheck(true)
        await model.checkNow()
        await links.setInstalled(true)
        let waiting = "Updating Brave is still running. Wait until it has finished."
        #expect(model.dailyCheck.problem == waiting && links.activity.problem == waiting)
        #expect(!app.scene.system.jobIsLoaded && !app.scene.exists(app.locations.routerApp))
        #expect(script.checkOnlyAsked == [false] && model.activity.isBusy)
        model.stop()
        await run.value
        await links.setInstalled(true)
        #expect(links.isInstalled)
    }

    @Test func theDailyCheckIsNotTurnedOffWhileAnUpdateOutsideTheAppRuns() async throws {
        defer { app.remove() }
        await model.setDailyCheck(true)
        let held = try #require(try UpdaterRunLock.take(at: app.locations.updateRunLock))
        await model.setDailyCheck(false)
        #expect(model.dailyCheck.problem == "An update run is in progress. Wait until it has finished. Nothing was changed.")
        #expect(model.dailyCheckIsOn && app.scene.system.jobIsLoaded && app.scene.exists(app.locations.updateRunLock))
        held.release()
        await model.setDailyCheck(false)
        #expect(!model.dailyCheckIsOn && model.dailyCheck.problem == nil)
    }

    @Test func oneActivityShowsItsNotesInOrderAndRunsOneThingAtATime() async {
        defer { app.remove() }
        let activity = Activity(longWork: app.longWork)
        let run = Task {
            await activity.run("Counting") { messages, stop in
                messages(.note("First step."))
                messages(.note("Second step."))
                try stop.waitUntilRequested()
            }
        }
        await app.until(activity.$step) { $0 == "Second step." }
        #expect(await activity.run("Counting again") { _, _ in 1 } == nil)
        #expect(activity.problem == "Counting is still running. Wait until it has finished.")
        #expect(await Activity(longWork: LongWork()).run("Elsewhere") { _, _ in 2 } == 2)
        activity.stopWork()
        await run.value
        #expect(activity.problem == nil && activity.wasStopped && !activity.isBusy && !app.longWork.isRunning)
        #expect(await activity.run("Counting again") { _, _ in 3 } == 3)
    }

    @Test func everyNoteIsShownBeforeTheWorkIsCalledFinished() async {
        defer { app.remove() }
        let activity = Activity()
        let outcome = await activity.run("Warning") { messages, _ -> Int in
            (1...200).forEach { messages(.warning("Warning \($0)")) }
            return 7
        }
        #expect(outcome == 7 && activity.warnings.count == 200 && activity.warnings.last == "Warning 200")
    }

    @Test func aFinishedUpdateSaysWhatItDidInTheShortFormAndReadsTheStateAgain() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        await model.updateNow()
        #expect(model.outcome == "Brave 1.101.5 was fetched and checked. Each profile takes it at its next start.")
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
        #expect(UpdatesModel.sentence(for: .nothingToDo(master: "159.1.101.5"), checkOnly: true)
            == "Brave 1.101.5 is the latest version.")
        #expect(UpdatesModel.sentence(for: .nothingToDo(master: "159.1.101.5"), checkOnly: false)
            == "Nothing was fetched. Brave 1.101.5 is already the latest version.")
        #expect(UpdatesModel.sentence(for: .nothingToDo(master: nil), checkOnly: false) == "There is nothing to do.")
        #expect(UpdatesModel.sentence(for: .anotherRunIsInProgress, checkOnly: true)
            == "Another update is running. Try again in a moment.")
        #expect(UpdatesModel.sentence(for: .failed(.couldNotReachBrave("no answer.")), checkOnly: true)
            == "Brave could not be reached: no answer.")
    }

    @Test func aFailedUpdateIsShownAsAProblem() async {
        defer { app.remove() }
        script.outcome = .failed(.failed("the downloaded Brave was refused."))
        await model.updateNow()
        #expect(model.activity.problem == "The update failed: the downloaded Brave was refused." && model.outcome == nil)
        #expect(model.lastCheckText.hasSuffix(". The update failed: the downloaded Brave was refused."))
    }

    private func modelWithClock(at time: Date) -> UpdatesModel {
        UpdatesModel(services: app.services, longWork: app.longWork, now: { time })
    }

    @Test func aCheckFromTheWindowShowsAsTheLastCheckAndTheLatestVersionAtOnce() async throws {
        defer { app.remove() }
        let later = app.scene.now.addingTimeInterval(7200)
        let model = modelWithClock(at: later)
        try app.scene.makeMaster()
        let status = UpdateStatus(text: "").recording(.ok, "checked", at: app.scene.now, latestVersion: "1.101.5",
                                                      masterVersion: "159.1.101.5")
        #expect(status.replace(app.locations.updateStatus))
        script.outcome = .updateAvailable(version: "1.101.6")
        await model.refresh()
        #expect(model.latestText == "Brave 1.101.5")
        await model.checkNow()
        #expect(model.latestText == "Brave 1.101.6")
        #expect(model.lastCheckText == "\(later.formatted(date: .abbreviated, time: .shortened)). It succeeded.")
    }

    @Test func aNewerCheckInTheStatusFileReplacesTheOneFromTheWindow() async throws {
        defer { app.remove() }
        let earlier = app.scene.now.addingTimeInterval(-7200)
        let model = modelWithClock(at: earlier)
        try app.scene.makeMaster()
        script.outcome = .updateAvailable(version: "1.101.6")
        await model.checkNow()
        let status = UpdateStatus(text: "").recording(.ok, "checked", at: app.scene.now, latestVersion: "1.101.7",
                                                      masterVersion: "159.1.101.5")
        #expect(status.replace(app.locations.updateStatus))
        await model.refresh()
        #expect(model.latestText == "Brave 1.101.7")
        #expect(model.lastCheckText == "\(app.scene.now.formatted(date: .abbreviated, time: .shortened)). It succeeded.")
    }

    @Test func aRefusedOrStoppedRunIsNotCalledACheck() async {
        defer { app.remove() }
        #expect(app.longWork.begin("Removing Brave Work"))
        await model.checkNow()
        #expect(model.lastCheckText == "Never" && model.checkFromHere == nil)
    }

    @Test func turningTheDailyCheckOffKeepsWhatIsKnownAboutBrave() async throws {
        defer { app.remove() }
        try app.scene.makeMaster()
        await model.setDailyCheck(true)
        let status = UpdateStatus(text: "").recording(.ok, "checked", at: app.scene.now, latestVersion: "1.101.5",
                                                      masterVersion: "159.1.101.5")
        #expect(status.replace(app.locations.updateStatus))
        await model.updateNow()
        await model.setDailyCheck(false)
        #expect(!model.dailyCheckIsOn && model.latestText == "Brave 1.101.5" && model.lastCheckText != "Never")
        #expect(model.fetchedText == "Brave 1.101.5" && app.scene.exists(app.locations.updateStatus))
    }

    @Test func aNewOperationClearsTheNoticeOfTheLastOne() async {
        defer { app.remove() }
        await model.setDailyCheck(true)
        #expect(model.notice == UpdatesModel.noticeAfterTurningOn)
        await model.checkNow()
        #expect(model.notice == nil)
    }

    @Test func updateNowWithNothingToDoSaysSoInItsOwnWords() async {
        defer { app.remove() }
        script.outcome = .nothingToDo(master: "159.1.101.5")
        await model.updateNow()
        #expect(model.outcome == "Nothing was fetched. Brave 1.101.5 is already the latest version.")
        await model.checkNow()
        #expect(model.outcome == "Brave 1.101.5 is the latest version.")
    }

    @Test func theDailyCheckIsTurnedOnAndOffWithTheProgramsTheAppShips() async {
        defer { app.remove() }
        await model.setDailyCheck(true)
        #expect(model.dailyCheckIsOn && model.notice == UpdatesModel.noticeAfterTurningOn)
        #expect(UpdatesModel.noticeAfterTurningOn.contains("at 11:17 each day and at login"))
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
