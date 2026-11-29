import Foundation

struct UpdaterAgent {
    static let label = "local.brave-profiles.update"
    static let launchctl = URL(fileURLWithPath: "/bin/launchctl")

    let tools: ToolRunner

    func askToCheckNow() throws {
        let service = "gui/\(getuid())/\(UpdaterAgent.label)"
        let result = try tools.run(UpdaterAgent.launchctl, ["kickstart", service])
        guard result.exitStatus == 0 else {
            let said = PrintableText.cleaned(result.output)
            throw Problem("launchctl kickstart \(service) ended with status \(result.exitStatus). \(said)")
        }
    }
}
