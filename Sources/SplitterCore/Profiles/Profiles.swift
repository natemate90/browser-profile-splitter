import Foundation

public struct Profiles {
    let tools: ProfileTools

    public init(launcherProgram: URL, showLine: @escaping (String) -> Void, showWarning: @escaping (String) -> Void) {
        tools = .onThisMac(launcherProgram: launcherProgram, output: Output(line: showLine, warning: showWarning))
    }

    init(tools: ProfileTools) {
        self.tools = tools
    }

    public func launcher(of name: ProfileName) -> URL {
        locations.launcher(of: name)
    }

    public func dataFolder(of name: ProfileName) -> URL {
        locations.data(of: name)
    }

    public func list() throws -> [ProfileSummary] {
        try requireOrdinaryUserWithOwnHome()
        return ProfileLister(locations: locations, apps: tools.apps).summaries
    }

    public func requireNoProfile(named name: ProfileName) throws {
        try requireOrdinaryUserWithOwnHome()
        try installer.requireNoTrace(of: name)
    }

    public func storedLogo(of name: ProfileName) throws -> URL? {
        try storedLogo.file(of: name)
    }

    public func findLogo(_ source: String) throws -> LogoSearchOutcome {
        try requireOrdinaryUserWithOwnHome()
        let search = SiteLogoSearch(fetcher: tools.sites, output: output)
        return try LogoSource(home: locations.home, search: search).logo(from: source)
    }

    public func add(_ request: NewProfile) throws -> AddedProfile {
        try logged("Adding the profile \"\(request.name.text)\"") {
            try ProfileAddition(locations: locations, installer: installer, storedLogo: storedLogo,
                                iconChange: iconChange, apps: tools.apps, log: log).add(request)
        }
    }

    public func changeIcon(_ request: IconRequest) throws {
        try logged("Changing the icon of \"\(request.name.text)\"") {
            try iconChange.apply(request)
        }
    }

    public func removalPlan(for name: ProfileName, deletingData: Bool) throws -> RemovalPlan {
        try requireOrdinaryUserWithOwnHome()
        return try planner.plan(for: name, deletingData: deletingData)
    }

    public func remove(_ plan: RemovalPlan, confirmation: DataDeletionConfirmation?) throws -> [RemovedItem] {
        try logged("Removing the profile \"\(plan.profile.text)\"") {
            try ProfileRemoval(locations: locations, planner: planner, log: log, now: tools.now)
                .remove(plan, confirmation: confirmation)
        }
    }

    private var locations: Locations { tools.locations }
    private var log: LogFile { LogFile(locations.launcherLog) }
    private var planner: RemovalPlanner { RemovalPlanner(locations: locations, apps: tools.apps) }
    private var storedLogo: StoredLogo { StoredLogo(locations: locations, output: output) }

    private var output: Output {
        Output(line: tools.output.line, warning: { [tools, log] text in
            tools.output.warning(text)
            log.record(text)
        })
    }

    private var installer: ProfileInstaller {
        ProfileInstaller(locations: locations, bundleCheck: BraveBundleCheck(verifier: tools.verifier),
                         launcherProgram: tools.launcherProgram, output: output)
    }

    private var iconChange: IconChange {
        let copyUpdater = CopyUpdater(locations: locations, bundleCheck: BraveBundleCheck(verifier: tools.verifier),
                                      icons: tools.icons, log: log)
        return IconChange(locations: locations, installer: installer, storedLogo: storedLogo, apps: tools.apps,
                          copyRefresh: CopyRefresh(locations: locations, copyUpdater: copyUpdater), output: output,
                          now: tools.now)
    }

    private func requireOrdinaryUserWithOwnHome() throws {
        guard tools.userID != 0 else {
            throw Problem("this must not run as root.")
        }
        guard Files.isOwnFolderNotLink(locations.home) else {
            throw Problem("the home folder is not valid.")
        }
    }

    private func logged<Outcome>(_ deed: String, _ work: () throws -> Outcome) throws -> Outcome {
        try requireOrdinaryUserWithOwnHome()
        do {
            let outcome = try work()
            log.record("\(deed) finished.", at: tools.now())
            return outcome
        } catch {
            log.record("\(deed) failed: \(error.localizedDescription)", at: tools.now())
            throw error
        }
    }
}
