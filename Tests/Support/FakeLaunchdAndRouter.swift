#if DEBUG
import Foundation
@testable import SplitterCore

final class FakeLaunchdAndRouter: ToolRunner, RouterProcesses, WebLinkOpeners {
    static let launchctl = "/bin/launchctl"
    static let codesign = "/usr/bin/codesign"

    var jobIsLoaded = false
    var refusesToLoad = false
    var refusesToSign = false
    var refusesToRegister = false
    var routerIsRunning = false
    var routerRefusesToQuit = false
    var userKeepsTheOtherBrowser = false
    private(set) var askedToOpenWebLinks: [URL] = []
    var appsOpeningWebLinks: [String: URL] = [:]
    var afterRunning: (RecordingTools.Call) -> Void = { _ in }
    private(set) var calls: [RecordingTools.Call] = []
    private(set) var loadedFiles: [String] = []
    private(set) var quitRequests = 0
    var pauses: [TimeInterval] = []

    var launchctlActions: [String] {
        calls.filter { $0.tool.path == FakeLaunchdAndRouter.launchctl }.compactMap(\.arguments.first)
    }

    var toolNames: [String] { calls.map(\.tool.lastPathComponent) }

    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult {
        let call = RecordingTools.Call(tool: tool, arguments: arguments)
        calls.append(call)
        defer { afterRunning(call) }
        switch (tool.path, arguments.first) {
        case (FakeLaunchdAndRouter.launchctl, "print"): return status(jobIsLoaded ? 0 : 113)
        case (FakeLaunchdAndRouter.launchctl, "bootout"): return status(unload() ? 0 : 3)
        case (FakeLaunchdAndRouter.launchctl, "bootstrap"): return status(load(arguments.last ?? "") ? 0 : 5)
        case (FakeLaunchdAndRouter.codesign, _): return status(sign(arguments.last ?? "") ? 0 : 1)
        case (_, "-f"), (_, "-u"): return status(refusesToRegister ? 1 : 0)
        case (_, "--register"): return status(0)
        default: return status(1)
        }
    }

    func isRunning(_ router: URL) -> Bool {
        routerIsRunning
    }

    func quit(_ router: URL, waitingWith pause: (TimeInterval) -> Void) -> Bool {
        quitRequests += 1
        if !routerRefusesToQuit { routerIsRunning = false }
        return !routerIsRunning
    }

    func app(opening address: URL) -> URL? {
        appsOpeningWebLinks[address.scheme ?? ""]
    }

    func askToOpenWebLinks(with app: URL) throws {
        askedToOpenWebLinks.append(app)
        if userKeepsTheOtherBrowser { throw CocoaError(.userCancelled) }
        appsOpeningWebLinks = ["http": app, "https": app]
    }

    private func status(_ exitStatus: Int32) -> ToolResult {
        ToolResult(exitStatus: exitStatus, output: exitStatus == 0 ? "" : "the fake tool refused")
    }

    private func unload() -> Bool {
        defer { jobIsLoaded = false }
        return jobIsLoaded
    }

    private func load(_ file: String) -> Bool {
        guard !refusesToLoad, !jobIsLoaded, Files.isFile(URL(fileURLWithPath: file)) else { return false }
        jobIsLoaded = true
        loadedFiles.append(file)
        return true
    }

    private func sign(_ app: String) -> Bool {
        guard !refusesToSign else { return false }
        let marker = URL(fileURLWithPath: app, isDirectory: true).appendingPathComponent("Contents/signed-ad-hoc")
        return (try? Data().write(to: marker)) != nil
    }
}

extension ProfileScene {
    var builtPsplit: URL { root.appendingPathComponent("bin/psplit") }
    var builtLinkRouter: URL { root.appendingPathComponent("bin/LinkRouter") }

    var shipped: ShippedPrograms {
        ShippedPrograms(psplit: builtPsplit, launcher: launcherProgram, linkRouter: builtLinkRouter)
    }

    func makeBuiltPrograms() throws {
        try write("the psplit program", to: builtPsplit)
        try write("the link router program", to: builtLinkRouter)
    }

    func makeApp(at app: URL, identifier: String) throws {
        let facts = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": identifier], format: .xml, options: 0)
        try write(facts, to: app.appendingPathComponent("Contents/Info.plist"))
    }

    func makeRouterAsTheBashInstallerDid() throws {
        try makeApp(at: locations.routerApp, identifier: "local.brave-profiles.link-router")
        try write("old router", to: locations.routerApp.appendingPathComponent("Contents/MacOS/brave-link-router"))
        try write("Work\n", to: locations.router.appendingPathComponent("order"))
        try write("1.5\n", to: locations.router.appendingPathComponent("switcher-seconds"))
    }

    func makeDailyJobAsTheBashInstallerDid() throws {
        try write("#!/bin/bash\n", to: locations.bashUpdater)
        try setPermissions(0o700, of: locations.bashUpdater)
        try write("old agent file", to: locations.updateAgent)
        try write("last_result=ok\n", to: locations.updateStatus)
        try write("", to: locations.updateRunLock)
        try write("stamp", to: locations.notice("started"))
        try write("leftover", to: locations.updateWork.appendingPathComponent("work.1/file"))
    }
}
#endif
