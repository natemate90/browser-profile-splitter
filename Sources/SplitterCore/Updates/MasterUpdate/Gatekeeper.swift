import Foundation

struct Gatekeeper {
    static let spctl = URL(fileURLWithPath: "/usr/sbin/spctl")

    let tools: ToolRunner

    func problem(with app: URL) -> String? {
        guard let assessment = try? tools.run(Gatekeeper.spctl, ["--assess", "--type", "execute", "-vv", app.path]),
              assessment.exitStatus == 0 else {
            return "Gatekeeper (spctl did not accept the app)"
        }
        let lines = assessment.output.split(separator: "\n").map(String.init)
        guard lines.contains(Brave.gatekeeperSource), lines.contains(where: namesBraveAsOrigin) else {
            return "Gatekeeper (accepted, but not as notarized Developer ID software from Brave)"
        }
        return nil
    }

    private func namesBraveAsOrigin(_ line: String) -> Bool {
        line.hasPrefix(Brave.gatekeeperOriginStart) && line.hasSuffix(Brave.gatekeeperOriginEnd)
            && line.count > Brave.gatekeeperOriginStart.count + Brave.gatekeeperOriginEnd.count
    }
}
