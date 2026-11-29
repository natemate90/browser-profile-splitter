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

setvbuf(stdout, nil, _IOLBF, 0)
let walkthrough = Walkthrough()
walkthrough.dailyCheckWasLoaded = Machine.dailyCheckIsLoaded()
for file in Place.routerFiles {
    walkthrough.routerFilesBefore[file] = Place.contents(of: file)
}

walkthrough.step("a. the app starts and shows its sidebar", walkthrough.appStarts)
if walkthrough.failures == 0 {
    walkthrough.step("b. installed parts", walkthrough.installedPartsAreUpdated)
    walkthrough.step("c. New Profile checks the name and creates the profile", walkthrough.profileIsCreated)
    walkthrough.step("d. Remove keeps the data and Return cancels", walkthrough.removalIsCancelledThenKeepsTheData)
    walkthrough.step("e. the kept data is used again", walkthrough.keptDataIsUsedAgain)
    walkthrough.step("f. the data goes only after typing delete", walkthrough.dataIsDeletedAfterTheWord)
    walkthrough.step("g. Updates: Check Now and the daily check", walkthrough.updatesPaneWorks)
    walkthrough.step("h. Links: time and order", walkthrough.linksPaneWorks)
}

if walkthrough.layoutProblems.isEmpty {
    walkthrough.report(passed: true, "i. layout", "the sidebar was on screen in a sane frame after each of \(walkthrough.layoutChecks) steps")
} else {
    walkthrough.layoutProblems.forEach { walkthrough.report(passed: false, "i. layout", $0) }
}

walkthrough.step("j. the machine is left as it was found", walkthrough.leaveTheMachineAsFound)
if walkthrough.startedTheApp { walkthrough.app?.terminate() }

print(walkthrough.failures == 0 ? "All steps passed." : "\(walkthrough.failures) step(s) failed.")
exit(walkthrough.failures == 0 ? 0 : 1)
