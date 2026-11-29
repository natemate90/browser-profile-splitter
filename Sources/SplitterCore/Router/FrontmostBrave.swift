import Foundation

public struct FrontmostBrave {
    static let lsappinfo = URL(fileURLWithPath: "/usr/bin/lsappinfo")
    static let secondsToWait: TimeInterval = 2
    static let mostAppsAsked = 48

    let tools: ToolRunner

    public init() {
        tools = ProcessToolRunner(secondsToWait: FrontmostBrave.secondsToWait)
    }

    init(tools: ToolRunner) {
        self.tools = tools
    }

    public func process(among wanted: Set<pid_t>) -> pid_t? {
        guard let list = answer(to: ["visibleProcessList"]) else { return nil }
        let ordered = FrontmostBrave.serialNumbers(in: list)
        guard !ordered.isEmpty else { return nil }
        let candidates = bravesOnly(among: ordered) ?? ordered
        for serial in candidates.prefix(FrontmostBrave.mostAppsAsked) {
            guard let info = answer(to: ["info", "-only", "pid", serial + ":"]),
                  let process = FrontmostBrave.processNumber(in: info) else { continue }
            if wanted.contains(process) { return process }
        }
        return nil
    }

    static func serialNumbers(in text: String) -> [String] {
        text.matches(of: #/ASN:0x[0-9a-fA-F]+-0x[0-9a-fA-F]+/#).map { String($0.output) }
    }

    static func processNumber(in info: String) -> pid_t? {
        guard let match = info.firstMatch(of: #/"pid"\s*=\s*([0-9]+)/#) else { return nil }
        return pid_t(match.output.1)
    }

    private func bravesOnly(among ordered: [String]) -> [String]? {
        guard let found = answer(to: ["find", "bundleid=" + Brave.bundleIdentifier]) else { return nil }
        let braves = Set(FrontmostBrave.serialNumbers(in: found))
        let narrowed = ordered.filter(braves.contains)
        return narrowed.isEmpty ? nil : narrowed
    }

    private func answer(to arguments: [String]) -> String? {
        guard let result = try? tools.run(FrontmostBrave.lsappinfo, arguments), result.exitStatus == 0 else { return nil }
        return result.output
    }
}
