import Foundation
import SplitterCore

struct BundledPrograms {
    let folder: URL

    static var ofThisApp: BundledPrograms {
        let program = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return BundledPrograms(folder: program.resolvingSymlinksInPath().deletingLastPathComponent())
    }

    var shipped: ShippedPrograms {
        ShippedPrograms(psplit: program("psplit"), launcher: program("Launcher"), linkRouter: program("LinkRouter"))
    }

    private func program(_ name: String) -> URL {
        folder.appendingPathComponent(name)
    }
}
