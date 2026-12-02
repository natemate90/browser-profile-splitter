import AppKit
import ApplicationServices
import Foundation

func refuse(_ reason: String) -> Never {
    FileHandle.standardError.write(Data("Refused: \(reason)\n".utf8))
    exit(2)
}

guard Place.exists(Place.permission) else {
    refuse("this tool adds and removes a profile. Create the file .walkthrough-allowed in the home folder of a throwaway test Mac to allow it.")
}
guard AXIsProcessTrusted() else {
    refuse("this process has no Accessibility permission.")
}
guard !Place.exists(Place.launcher), !Place.exists(Place.data) else {
    refuse("a profile named \(Place.profile) already exists here.")
}
guard !Place.exists(ChromePlace.launcher), !Place.exists(ChromePlace.data) else {
    refuse("a profile named \(ChromePlace.profile) already exists here.")
}
guard !Place.exists(Place.csvFolder), !TestRule.stored().contains(where: { $0.contains(TestRule.domain) }) else {
    refuse("the folder \(Place.csvFolder.lastPathComponent) or a rule for \(TestRule.domain) already exists here.")
}

guard Place.routerFiles.allSatisfy(Place.canBePutBack) else {
    refuse("a file with link settings cannot be read, so it could not be put back.")
}

setvbuf(stdout, nil, _IOLBF, 0)
let walkthrough = Walkthrough()
walkthrough.dailyCheckWasLoaded = Machine.dailyCheckIsLoaded()
walkthrough.routerWasRunning = Machine.running(Place.routerIdentifier) != nil
for file in Place.routerFiles {
    walkthrough.routerFilesBefore[file] = Place.bytes(of: file)
}

walkthrough.step("a. the app starts and shows its sidebar", walkthrough.appStarts)
if walkthrough.failures == 0 {
    walkthrough.step("b. installed parts", walkthrough.installedPartsAreUpdated)
    walkthrough.step("c. New Profile checks the name and creates the profile", walkthrough.profileIsCreated)
    walkthrough.step("d. Remove keeps the data and Return cancels", walkthrough.removalIsCancelledThenKeepsTheData)
    walkthrough.step("e. the kept data is used again", walkthrough.keptDataIsUsedAgain)
    walkthrough.step("f. Links: rules in the list", walkthrough.rulesAreChangedInTheList)
    walkthrough.step("g. Links: rules as a CSV file", walkthrough.rulesAreExportedAndImported)
    walkthrough.step("h. a link follows its rule", walkthrough.linkFollowsItsRule)
    walkthrough.step("i. the data goes only after typing delete", walkthrough.dataIsDeletedAfterTheWord)
    walkthrough.step("j. Chrome: a profile is added, opened and removed", walkthrough.chromeProfileIsAddedOpenedAndRemoved)
    walkthrough.step("k. Updates: Check Now and the daily check", walkthrough.updatesPaneWorks)
    walkthrough.step("l. Links: time and order", walkthrough.linksPaneWorks)
}

if walkthrough.layoutProblems.isEmpty {
    walkthrough.report(passed: true, "m. layout", "the sidebar was on screen in a sane frame after each of \(walkthrough.layoutChecks) steps")
} else {
    walkthrough.layoutProblems.forEach { walkthrough.report(passed: false, "m. layout", $0) }
}

walkthrough.step("n. the machine is left as it was found", walkthrough.leaveTheMachineAsFound)
if walkthrough.startedTheApp { walkthrough.app?.terminate() }

print(walkthrough.failures == 0 ? "All steps passed." : "\(walkthrough.failures) step(s) failed.")
exit(walkthrough.failures == 0 ? 0 : 1)
