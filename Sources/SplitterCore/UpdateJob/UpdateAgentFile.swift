import Foundation

struct UpdateAgentFile {
    static let hour = 11
    static let minute = 17
    static let permissions = 0o644

    let locations: Locations

    var file: URL { locations.updateAgent }

    func facts(running program: URL) -> [String: Any] {
        [
            "Label": UpdaterAgent.label,
            "ProgramArguments": [program.path, "update"],
            "StartCalendarInterval": ["Hour": UpdateAgentFile.hour, "Minute": UpdateAgentFile.minute],
            "RunAtLoad": true,
            "ProcessType": "Background",
            "StandardOutPath": "/dev/null",
            "StandardErrorPath": locations.updateAgentErrors.path,
        ]
    }

    func write(running program: URL) throws {
        let folder = locations.launchAgents
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard Files.isOwnFolderNotLink(folder) else {
            throw Problem("\(folder.path) is a link or is not yours.")
        }
        let list = try PropertyListSerialization.data(fromPropertyList: facts(running: program), format: .xml, options: 0)
        try Files.replace(file, with: list, permissions: UpdateAgentFile.permissions)
    }
}
