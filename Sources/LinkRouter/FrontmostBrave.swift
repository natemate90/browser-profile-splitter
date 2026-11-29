import Foundation
import SplitterCore

final class OutputBox {
    var data = Data()
}

enum FrontmostBrave {
    static let lsappinfo = "/usr/bin/lsappinfo"

    static func process(among wanted: Set<pid_t>) -> pid_t? {
        guard let list = run(lsappinfo, ["visibleProcessList"], seconds: 2) else { return nil }
        let ordered = serialNumbers(in: list)
        guard !ordered.isEmpty else { return nil }
        var candidates = ordered
        if let found = run(lsappinfo, ["find", "bundleid=" + Brave.bundleIdentifier], seconds: 2) {
            let braves = Set(serialNumbers(in: found))
            let narrowed = ordered.filter { braves.contains($0) }
            if !narrowed.isEmpty { candidates = narrowed }
        }
        for serial in candidates.prefix(48) {
            guard let info = run(lsappinfo, ["info", "-only", "pid", serial + ":"], seconds: 2),
                  let pid = processNumber(in: info) else { continue }
            if wanted.contains(pid) { return pid }
        }
        return nil
    }

    static func serialNumbers(in text: String) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: "ASN:0x[0-9a-fA-F]+-0x[0-9a-fA-F]+") else {
            return []
        }
        let whole = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: whole).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }

    static func processNumber(in info: String) -> pid_t? {
        guard let range = info.range(of: "\"pid\"\\s*=\\s*[0-9]+", options: .regularExpression) else { return nil }
        return pid_t(info[range].filter(\.isNumber))
    }

    private static func run(_ path: String, _ arguments: [String], seconds: Double) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let box = OutputBox()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            box.data = pipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        if done.wait(timeout: .now() + seconds) == .timedOut {
            process.terminate()
            return nil
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: box.data, encoding: .utf8)
    }
}
