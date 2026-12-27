import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct ProcessArgumentsTests {
    static let work = "/profiles/data/Work"
    static let program = "/profiles/apps.noindex/Brave Work.app/Contents/MacOS/Brave Browser"

    private func procArgs2(count: Int32, strings: [String], padding: Int = 3) -> [UInt8] {
        var bytes = withUnsafeBytes(of: count) { Array($0) }
        bytes += Array(ProcessArgumentsTests.program.utf8) + [UInt8](repeating: 0, count: padding + 1)
        for text in strings { bytes += Array(text.utf8) + [0] }
        return bytes
    }

    private func runs(_ arguments: [String], withDataFolder folder: String = ProcessArgumentsTests.work) -> Bool {
        FixedProcessArguments(byProcess: [7: arguments]).runs(7, withDataFolder: folder)
    }

    @Test func readsTheArgumentsAndLeavesTheEnvironmentOut() {
        let bytes = procArgs2(count: 3, strings: [ProcessArgumentsTests.program, "--user-data-dir=/profiles/data/Work",
                                                  "--disable-brave-update", "HOME=/home/someone", "LANG=en_GB.UTF-8"])
        #expect(SysctlProcessArguments.arguments(inProcArgs2: bytes)
            == [ProcessArgumentsTests.program, "--user-data-dir=/profiles/data/Work", "--disable-brave-update"])
    }

    @Test func readsArgumentsWithoutPaddingAfterTheProgramPath() {
        let bytes = procArgs2(count: 2, strings: ["Brave Browser", "--no-startup-window"], padding: 0)
        #expect(SysctlProcessArguments.arguments(inProcArgs2: bytes) == ["Brave Browser", "--no-startup-window"])
    }

    @Test func refusesCutOffOrBrokenBytes() {
        let whole = procArgs2(count: 2, strings: ["Brave Browser", "--no-startup-window"])
        #expect(SysctlProcessArguments.arguments(inProcArgs2: Array(whole.dropLast())) == nil)
        #expect(SysctlProcessArguments.arguments(inProcArgs2: procArgs2(count: 3, strings: ["one", "two"])) == nil)
        #expect(SysctlProcessArguments.arguments(inProcArgs2: procArgs2(count: -1, strings: [])) == nil)
        #expect(SysctlProcessArguments.arguments(inProcArgs2: [2, 0]) == nil)
        #expect(SysctlProcessArguments.arguments(inProcArgs2: [2, 0, 0, 0] + Array("no end".utf8)) == nil)
    }

    @Test func readsTheArgumentsOfThisVeryProcess() {
        #expect(SysctlProcessArguments().arguments(of: getpid()) == CommandLine.arguments)
    }

    @Test func aProcessRunsTheDataFolderItWasGiven() {
        #expect(runs(["Brave Browser", "--user-data-dir=/profiles/data/Work", "--disable-brave-update"]))
        #expect(runs(["Brave Browser", "--user-data-dir=/profiles/data/Work/"]))
        #expect(runs(["Brave Browser", "--user-data-dir=/profiles/data/Personal", "--user-data-dir=/profiles/data/Work"]))
    }

    @Test func aProcessWithAnotherOrNoDataFolderIsNotTheProfile() {
        #expect(!runs(["Brave Browser", "--user-data-dir=/regular/Brave-Browser", "--no-startup-window"]))
        #expect(!runs(["Brave Browser", "--user-data-dir=/profiles/data/Work-Old"]))
        #expect(!runs(["Brave Browser", "--no-startup-window"]))
        #expect(!runs(["--user-data-dir=/profiles/data/Work"]))
        #expect(!runs(["Brave Browser", "--", "--user-data-dir=/profiles/data/Work"]))
        #expect(!runs(["Brave Browser", "--user-data-dir=profiles/data/Work"], withDataFolder: "profiles/data/Work"))
        #expect(!runs(["Brave Browser", "--user-data-dir="]))
        #expect(!FixedProcessArguments().runs(7, withDataFolder: ProcessArgumentsTests.work))
    }

    @Test func aProcessIsSeenToRunWithOtherDataOnlyWhenItsArgumentsCanBeReadAndNameNoneOrAnother() {
        let arguments = FixedProcessArguments(byProcess: [
            11: ["Brave Browser", "--user-data-dir=/profiles/data/Work", "--disable-brave-update"],
            12: ["Brave Browser", "--user-data-dir=/regular/Brave-Browser", "--no-startup-window"],
            13: ["Brave Browser", "--no-startup-window"],
        ])
        #expect(!arguments.isSeenToRun(11, withOtherDataThan: ProcessArgumentsTests.work))
        #expect(arguments.isSeenToRun(12, withOtherDataThan: ProcessArgumentsTests.work))
        #expect(arguments.isSeenToRun(13, withOtherDataThan: ProcessArgumentsTests.work))
        #expect(!arguments.isSeenToRun(14, withOtherDataThan: ProcessArgumentsTests.work))
    }

    @Test func keepsOnlyTheInstancesThatRunTheDataFolder() {
        let arguments = FixedProcessArguments(byProcess: [
            11: ["Brave Browser", "--user-data-dir=/profiles/data/Work", "--disable-brave-update"],
            12: ["Brave Browser", "--user-data-dir=/regular/Brave-Browser", "--no-startup-window"],
        ])
        #expect(arguments.instances(among: [11, 12, 13], withDataFolder: ProcessArgumentsTests.work) == [11])
        #expect(arguments.instances(among: [12, 13], withDataFolder: ProcessArgumentsTests.work).isEmpty)
        #expect(arguments.instances(among: [11, 12, 13], withDataFolder: nil) == [11, 12, 13])
    }

    @Test func theRegularBraveHasNoDataFolderToCheck() throws {
        let home = try TestHome()
        defer { home.remove() }
        let arguments = FixedProcessArguments(byProcess: [12: ["Brave Browser", "--no-startup-window"]])
        let dataFolder = home.locations.data(ofAppCopy: home.locations.installedBrave)?.path
        #expect(arguments.instances(among: [12], withDataFolder: dataFolder) == [12])
    }

    @Test func findsTheDataFolderOfEachAppCopyOnly() throws {
        let home = try TestHome()
        defer { home.remove() }
        let work = try #require(ProfileName("Work"))
        let locations = home.locations
        #expect(locations.data(ofAppCopy: locations.appCopy(of: work, browser: .brave)) == locations.data(of: work))
        #expect(locations.data(ofAppCopy: locations.appCopy(of: work, browser: .chrome)) == locations.data(of: work))
        #expect(locations.data(ofAppCopy: locations.launcher(of: work, browser: .brave)) == nil)
        #expect(locations.data(ofAppCopy: locations.installedBrave) == nil)
        #expect(locations.data(ofAppCopy: locations.appCopies.appendingPathComponent("Firefox Work.app")) == nil)
    }
}
