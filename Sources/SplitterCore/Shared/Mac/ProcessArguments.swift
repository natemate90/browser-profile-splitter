import Foundation

public protocol ProcessArguments {
    func arguments(of process: pid_t) -> [String]?
}

extension ProcessArguments {
    public func instances(among processes: [pid_t], withDataFolder folder: String?) -> [pid_t] {
        guard let folder else { return processes }
        return processes.filter { runs($0, withDataFolder: folder) }
    }

    public func runs(_ process: pid_t, withDataFolder folder: String) -> Bool {
        guard let arguments = arguments(of: process),
              let given = DataFolderSwitch.value(in: arguments) else { return false }
        return DataFolderSwitch.samePlace(given, folder)
    }

    public func isSeenToRun(_ process: pid_t, withOtherDataThan folder: String) -> Bool {
        guard let arguments = arguments(of: process) else { return false }
        guard let given = DataFolderSwitch.value(in: arguments) else { return true }
        return !DataFolderSwitch.samePlace(given, folder)
    }
}

enum DataFolderSwitch {
    static let prefix = "--user-data-dir="

    static func value(in arguments: [String]) -> String? {
        let switches = arguments.dropFirst().prefix { $0 != "--" }
        guard let last = switches.last(where: { $0.hasPrefix(prefix) }) else { return nil }
        let value = String(last.dropFirst(prefix.count))
        return value.hasPrefix("/") ? value : nil
    }

    static func samePlace(_ first: String, _ second: String) -> Bool {
        standardized(first) == standardized(second)
    }

    private static func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
    }
}

public struct SysctlProcessArguments: ProcessArguments {
    public init() {}

    public func arguments(of process: pid_t) -> [String]? {
        bytes(of: process).flatMap(SysctlProcessArguments.arguments(inProcArgs2:))
    }

    static func arguments(inProcArgs2 bytes: [UInt8]) -> [String]? {
        let countSize = MemoryLayout<Int32>.size
        guard bytes.count >= countSize else { return nil }
        let count = bytes.prefix(countSize).withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var rest = bytes.dropFirst(countSize)
        guard count >= 0, let endOfExecutablePath = rest.firstIndex(of: 0) else { return nil }
        rest = rest[endOfExecutablePath...].drop { $0 == 0 }
        var arguments: [String] = []
        while arguments.count < count {
            guard let end = rest.firstIndex(of: 0) else { return nil }
            arguments.append(String(decoding: rest[..<end], as: UTF8.self))
            rest = rest[(end + 1)...]
        }
        return arguments
    }

    private func bytes(of process: pid_t) -> [UInt8]? {
        guard let space = argumentSpace() else { return nil }
        var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, process]
        var buffer = [UInt8](repeating: 0, count: space)
        var size = space
        guard sysctl(&name, u_int(name.count), &buffer, &size, nil, 0) == 0 else { return nil }
        return Array(buffer.prefix(size))
    }

    private func argumentSpace() -> Int? {
        var name: [Int32] = [CTL_KERN, KERN_ARGMAX]
        var space: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctl(&name, u_int(name.count), &space, &size, nil, 0) == 0, space > 0 else { return nil }
        return Int(space)
    }
}
