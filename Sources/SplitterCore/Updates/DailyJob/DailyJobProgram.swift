import Foundation

struct DailyJobProgram {
    let program: URL
    let kind: UpdaterKind

    static func found(in locations: Locations) -> DailyJobProgram? {
        let known = [
            DailyJobProgram(program: locations.installedPsplit, kind: .psplit),
            DailyJobProgram(program: locations.bashUpdater, kind: .bashScript),
        ]
        return known.first(where: \.canRun) ?? known.first { Files.isFile($0.program) }
    }

    var canRun: Bool {
        Files.isFile(program) && FileManager.default.isExecutableFile(atPath: program.path)
    }

    func installTime(in locations: Locations) -> Date? {
        let recorded = SecondsText.value(Files.firstLine(of: locations.installTime) ?? "")
        guard kind == .psplit, recorded > 0 else { return Files.lastChange(of: program) }
        return Date(timeIntervalSince1970: TimeInterval(recorded))
    }
}
