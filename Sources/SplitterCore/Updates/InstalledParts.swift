import Foundation

public struct InstalledParts {
    let mac: Mac
    let output: Output

    public init(messages: @escaping MessageSink = { _ in }) {
        self.init(mac: .real, output: Output(sendingTo: messages))
    }

    init(mac: Mac, output: Output = .silent) {
        self.mac = mac
        self.output = output
    }

    public func differing(from shipped: ShippedPrograms) throws -> [URL] {
        let found = try parts(differingFrom: shipped)
        return found.programs + found.launchers + found.router
    }

    public func update(to shipped: ShippedPrograms) throws {
        let found = try parts(differingFrom: shipped)
        if !found.programs.isEmpty {
            _ = try Updates(mac: mac, output: output).turnOn(installing: shipped)
        } else if !found.launchers.isEmpty {
            _ = try Profiles(mac: mac, output: output).renewLaunchers(with: shipped.launcher)
        }
        if !found.router.isEmpty {
            _ = try RouterSetup(mac: mac, output: output).turnOn(installing: shipped.linkRouter)
        }
    }

    private struct Found {
        let programs: [URL]
        let launchers: [URL]
        let router: [URL]
    }

    private func parts(differingFrom shipped: ShippedPrograms) throws -> Found {
        let updates = try Updates(mac: mac).state(comparedWith: shipped)
        let router = try RouterSetup(mac: mac).state(comparedWith: shipped.linkRouter)
        return Found(programs: updates.dailyCheck == .off ? [] : updates.installedProgramsThatDiffer,
                     launchers: updates.launchersThatDiffer,
                     router: router.differsFromShipped ? [router.app] : [])
    }
}
