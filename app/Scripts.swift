import AppKit

let repoAddress = "https://github.com/natemate90/browser-profile-splitter"
let coffeeAddress = "https://buymeacoffee.com/natemate90"
let quarantineAttribute = "com.apple.quarantine"
let firstColour = "#3366CC"

enum Folders {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let base = home.appendingPathComponent("Library/Application Support/BraveProfiles", isDirectory: true)
    static let apps = base.appendingPathComponent("apps.noindex", isDirectory: true).path
    static let data = base.appendingPathComponent("data", isDirectory: true).path
    static let icons = base.appendingPathComponent("icons", isDirectory: true).path
    static let launchers = home.appendingPathComponent("Applications", isDirectory: true).path
}

func matches(_ text: String, _ pattern: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
}

func isValidProfileName(_ name: String) -> Bool {
    matches(name, "\\A[A-Za-z0-9][A-Za-z0-9 -]{0,30}\\z")
}

func isValidLabel(_ label: String) -> Bool {
    matches(label, "\\A[A-Za-z0-9][A-Za-z0-9 -]{0,11}\\z")
}

func isValidColour(_ colour: String) -> Bool {
    matches(colour, "\\A#[0-9A-Fa-f]{6}\\z")
}

func hexText(_ colour: NSColor) -> String? {
    guard let plain = colour.usingColorSpace(.sRGB) else { return nil }
    let parts = [plain.redComponent, plain.greenComponent, plain.blueComponent].map {
        Int((max(0, min(1, $0)) * 255).rounded())
    }
    let text = String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    return isValidColour(text) ? text : nil
}

func colour(fromHex text: String) -> NSColor? {
    guard isValidColour(text), let value = UInt32(text.dropFirst(), radix: 16) else { return nil }
    return NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                   blue: CGFloat(value & 255) / 255, alpha: 1)
}

func shellQuoted(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func isRealFolder(_ path: String) -> Bool {
    guard let info = try? FileManager.default.attributesOfItem(atPath: path) else { return false }
    return info[.type] as? FileAttributeType == .typeDirectory
}

struct Profile {
    let name: String

    var title: String { "Brave " + name }
    var launcherPath: String { Folders.launchers + "/Brave " + name + ".app" }
    var iconPath: String { Folders.icons + "/" + name + ".png" }

    static func installed() -> [Profile] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Folders.apps)) ?? []
        let names = files.compactMap { file -> String? in
            guard file.hasPrefix("Brave "), file.hasSuffix(".app") else { return nil }
            let name = String(file.dropFirst(6).dropLast(4))
            guard isValidProfileName(name), isRealFolder(Folders.apps + "/" + file) else { return nil }
            return name
        }
        return names.sorted { first, second in
            let order = first.caseInsensitiveCompare(second)
            if order == .orderedSame { return first < second }
            return order == .orderedAscending
        }.map { Profile(name: $0) }
    }

    static func exists(_ name: String) -> Bool {
        let files = FileManager.default
        return files.fileExists(atPath: Folders.apps + "/Brave " + name + ".app")
            || files.fileExists(atPath: Folders.launchers + "/Brave " + name + ".app")
            || files.fileExists(atPath: Folders.data + "/" + name)
    }
}

func commandLineToolsInstalled() -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
    process.arguments = ["-p"]
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return false }
    process.waitUntilExit()
    return process.terminationReason == .exit && process.terminationStatus == 0
}

struct StageProblem: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

enum Stage {
    static let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("local.browser-profile-splitter.app.\(getpid())", isDirectory: true)

    static var isTranslocated: Bool {
        Bundle.main.bundlePath.contains("/AppTranslocation/")
    }

    static func prepare(from source: URL?, to target: URL) throws {
        guard let source else { throw StageProblem(text: "The app has no Resources folder.") }
        let files = FileManager.default
        if files.fileExists(atPath: target.path) {
            try files.removeItem(at: target)
        }
        try files.copyItem(at: source, to: target)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: target.path)
        clearQuarantine(target)
    }

    static func clearQuarantine(_ root: URL) {
        removexattr(root.path, quarantineAttribute, XATTR_NOFOLLOW)
        guard let walker = FileManager.default.enumerator(atPath: root.path) else { return }
        for case let item as String in walker {
            removexattr(root.path + "/" + item, quarantineAttribute, XATTR_NOFOLLOW)
        }
    }

    static func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}

enum ScriptEnd {
    case code(Int32)
    case signal(Int32)
}

@MainActor
final class ScriptRunner {
    private var process: Process?
    var onOutput: ((String) -> Void)?
    var onEnd: ((ScriptEnd) -> Void)?

    var isRunning: Bool { process != nil }

    func run(script: URL, arguments: [String], folder: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path] + arguments
        process.currentDirectoryURL = folder
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let reader = pipe.fileHandleForReading
        let drained = DispatchGroup()
        drained.enter()
        reader.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                drained.leave()
                return
            }
            let text = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { self.onOutput?(text) }
        }
        process.terminationHandler = { ended in
            _ = drained.wait(timeout: .now() + 2)
            let end: ScriptEnd = ended.terminationReason == .exit
                ? .code(ended.terminationStatus) : .signal(ended.terminationStatus)
            DispatchQueue.main.async { self.finish(end) }
        }
        do {
            try process.run()
        } catch {
            reader.readabilityHandler = nil
            throw error
        }
        self.process = process
    }

    private func finish(_ end: ScriptEnd) {
        process = nil
        onEnd?(end)
    }
}
