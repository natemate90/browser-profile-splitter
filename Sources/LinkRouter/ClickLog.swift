import Foundation
import SplitterCore

struct Click {
    let link: String
    let copy: String
    let found: String
    let way: String
    let outcome: String
    let picked: String

    func line(at time: String) -> String {
        time
            + " link=" + link
            + " copy=\"" + copy + "\""
            + " found=" + found
            + " way=" + way
            + " outcome=" + outcome
            + " picked=" + picked + "\n"
    }
}

final class ClickLog {
    static let largestSize = 512 * 1024

    private let places: RouterPlaces
    private let lock = NSLock()
    private let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    init(places: RouterPlaces) {
        self.places = places
    }

    func record(link: String, copy: String, found: String, way: String, outcome: String,
                picked: String) {
        record(Click(link: link, copy: copy, found: found, way: way, outcome: outcome, picked: picked), at: Date())
    }

    func record(_ click: Click, at time: Date) {
        lock.lock()
        defer { lock.unlock() }
        let line = click.line(at: stamp.string(from: time))
        guard let bytes = line.data(using: .utf8) else { return }
        let files = FileManager.default
        let log = places.log.path
        let earlierLog = places.earlierLog.path
        try? files.createDirectory(atPath: places.folder.path, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        if let info = try? files.attributesOfItem(atPath: log),
           let size = info[.size] as? NSNumber, size.intValue > ClickLog.largestSize {
            try? files.removeItem(atPath: earlierLog)
            try? files.moveItem(atPath: log, toPath: earlierLog)
        }
        append(bytes, to: log)
        try? SmallTextFile.replace(places.lastClick, with: line)
    }

    private func append(_ bytes: Data, to log: String) {
        let descriptor = open(log, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        guard descriptor >= 0 else { return }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try? handle.write(contentsOf: bytes)
    }
}
