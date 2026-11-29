import Foundation

struct DailyJobService {
    static let label = "local.brave-profiles.update"
    static let launchctl = URL(fileURLWithPath: "/bin/launchctl")
    static let checksUntilUnloaded = 20
    static let secondsBetweenChecks: TimeInterval = 0.25

    let tools: ToolRunner
    var userID: uid_t = getuid()

    private var domain: String { "gui/\(userID)" }
    private var service: String { "\(domain)/\(DailyJobService.label)" }

    var isLoaded: Bool {
        (try? tools.run(DailyJobService.launchctl, ["print", service]))?.exitStatus == 0
    }

    func askToCheckNow() throws {
        let result = try tools.run(DailyJobService.launchctl, ["kickstart", service])
        guard result.exitStatus == 0 else {
            let said = PrintableText.cleaned(result.output)
            throw Problem("launchctl kickstart \(service) ended with status \(result.exitStatus). \(said)")
        }
    }

    @discardableResult
    func unload(waitingWith pause: (TimeInterval) -> Void) -> Bool {
        let wasLoaded = (try? tools.run(DailyJobService.launchctl, ["bootout", service]))?.exitStatus == 0
        var checks = 0
        while wasLoaded, checks < DailyJobService.checksUntilUnloaded, isLoaded {
            pause(DailyJobService.secondsBetweenChecks)
            checks += 1
        }
        return wasLoaded
    }

    func load(_ file: URL) throws {
        let result = try tools.run(DailyJobService.launchctl, ["bootstrap", domain, file.path])
        guard result.exitStatus == 0 else {
            let said = PrintableText.cleaned(result.output)
            throw Problem("macOS refused to load the daily run. The file is at \(file.path). \(said)")
        }
    }
}
