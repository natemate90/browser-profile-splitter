import Foundation

struct Locations {
    let home: URL
    let systemApplications: URL

    init(home: URL, systemApplications: URL = URL(fileURLWithPath: "/Applications", isDirectory: true)) {
        self.home = home
        self.systemApplications = systemApplications
    }

    static var ofCurrentUser: Locations {
        Locations(home: FileManager.default.homeDirectoryForCurrentUser)
    }

    var base: URL { folder("Library/Application Support/BraveProfiles", in: home) }
    var installedBrave: URL { folder(Brave.appFileName, in: systemApplications) }
    var installedChrome: URL { folder(Chrome.appFileName, in: systemApplications) }
    var googleUpdaterTool: URL { home.appendingPathComponent(Chrome.updaterToolPlace) }
    var launchers: URL { folder("Applications", in: home) }
    var launchAgents: URL { folder("Library/LaunchAgents", in: home) }

    var appCopies: URL { folder("apps.noindex", in: base) }
    var profileData: URL { folder("data", in: base) }
    var icons: URL { folder("icons", in: base) }
    var logos: URL { folder("logos", in: base) }
    var master: URL { folder("master.noindex", in: base) }
    var masterApp: URL { folder(Brave.appFileName, in: master) }
    var retiredCopies: URL { folder("previous.noindex", in: base) }
    var notices: URL { folder("notices", in: base) }
    var profileCopyLock: URL { folder("update.lock", in: base) }
    var updateWork: URL { folder("tmp.noindex", in: base) }
    var programs: URL { folder("bin", in: base) }
    var router: URL { folder("router", in: base) }
    var routerApp: URL { folder(RouterApp.fileName, in: launchers) }

    var launcherLog: URL { base.appendingPathComponent("launcher.log") }
    var updateLog: URL { base.appendingPathComponent("update.log") }
    var updateStatus: URL { base.appendingPathComponent("update-status") }
    var installedPsplit: URL { programs.appendingPathComponent("psplit") }
    var installedLauncher: URL { programs.appendingPathComponent("Launcher") }
    var installedLinkRouter: URL { programs.appendingPathComponent("LinkRouter") }
    var installTime: URL { programs.appendingPathComponent("installed-at") }
    var bashUpdater: URL { base.appendingPathComponent("brave-profile-update.sh") }
    var updateAgent: URL { launchAgents.appendingPathComponent(DailyJobService.label + ".plist") }
    var updateAgentErrors: URL { base.appendingPathComponent("update-agent.err") }
    var updateRunLock: URL { base.appendingPathComponent("update-run.lock") }
    var updateBusySince: URL { base.appendingPathComponent("update-busy-since") }
    var reopenMessageOfBashUpdater: URL { base.appendingPathComponent("update-reopen-message") }

    static let incomingMasterStart = ".incoming-"
    static let previousMasterStart = ".previous-"
    static let updateWorkFolderStart = "work."

    func newUpdateWorkFolder() -> URL {
        folder(Locations.updateWorkFolderStart + UUID().uuidString.prefix(8), in: updateWork)
    }

    func incomingMaster(madeByProcess processID: Int32) -> URL {
        folder("\(Locations.incomingMasterStart)\(processID).app", in: master)
    }

    func previousMaster(movedByProcess processID: Int32) -> URL {
        folder("\(Locations.previousMasterStart)\(processID).app", in: master)
    }

    func browser(of profile: ProfileName) -> Browser {
        browserNamedIn(appCopies, for: profile) ?? browserNamedIn(launchers, for: profile) ?? .brave
    }

    func appCopy(of profile: ProfileName) -> URL {
        appCopy(of: profile, browser: browser(of: profile))
    }

    func appCopy(of profile: ProfileName, browser: Browser) -> URL {
        folder(browser.appFileName(of: profile), in: appCopies)
    }

    func incomingCopy(of profile: ProfileName, madeByProcess processID: Int32) -> URL {
        folder("\(incomingCopyPrefix(of: profile))\(processID).app", in: appCopies)
    }

    func incomingCopyPrefix(of profile: ProfileName) -> String {
        ".incoming-\(profile.text)-"
    }

    func isIncomingCopy(_ name: String, of profile: ProfileName) -> Bool {
        let digits = processID(inIncomingCopyName: name, of: profile)
        return !digits.isEmpty && digits.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
    }

    func makerOfIncomingCopy(_ name: String, of profile: ProfileName) -> Int32? {
        isIncomingCopy(name, of: profile) ? Int32(processID(inIncomingCopyName: name, of: profile)) : nil
    }

    private func processID(inIncomingCopyName name: String, of profile: ProfileName) -> Substring {
        let prefix = incomingCopyPrefix(of: profile)
        guard name.hasPrefix(prefix), name.hasSuffix(".app") else { return "" }
        return name.dropFirst(prefix.count).dropLast(".app".count)
    }

    func retiredCopy(of profile: ProfileName, browser: Browser, at time: Date) -> URL {
        folder("\(browser.title(of: profile)) \(Timestamp.compact(time)).app", in: retiredCopies)
    }

    func data(of profile: ProfileName) -> URL {
        folder(profile.text, in: profileData)
    }

    func data(ofAppCopy app: URL) -> URL? {
        guard app.deletingLastPathComponent().standardizedFileURL.path == appCopies.standardizedFileURL.path,
              let profile = Browser.allCases.lazy.compactMap({ $0.profile(namedBy: app.lastPathComponent) }).first
        else { return nil }
        return data(of: profile)
    }

    func icon(of profile: ProfileName) -> URL {
        icons.appendingPathComponent(profile.text + ".png")
    }

    func colour(of profile: ProfileName) -> URL {
        icons.appendingPathComponent(profile.text + ".colour")
    }

    func label(of profile: ProfileName) -> URL {
        icons.appendingPathComponent(profile.text + ".label")
    }

    func logo(of profile: ProfileName) -> URL {
        logos.appendingPathComponent(profile.text + ".png")
    }

    func launcher(of profile: ProfileName) -> URL {
        launcher(of: profile, browser: browser(of: profile))
    }

    func launcher(of profile: ProfileName, browser: Browser) -> URL {
        folder(browser.appFileName(of: profile), in: launchers)
    }

    func routerStagingFolder(madeByProcess processID: Int32) -> URL {
        folder("router.\(processID)", in: updateWork)
    }

    func notice(_ stampName: String) -> URL {
        notices.appendingPathComponent(stampName)
    }

    private func browserNamedIn(_ parent: URL, for profile: ProfileName) -> Browser? {
        Browser.allCases.first { Files.existsEvenAsLink(folder($0.appFileName(of: profile), in: parent)) }
    }

    private func folder(_ name: String, in parent: URL) -> URL {
        parent.appendingPathComponent(name, isDirectory: true)
    }
}
