import Foundation

struct BuiltPrograms {
    let psplit: URL

    static var ofThisProcess: BuiltPrograms {
        let thisProgram = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return BuiltPrograms(psplit: thisProgram.resolvingSymlinksInPath())
    }

    var launcher: URL { neighbour("Launcher") }
    var linkRouter: URL { neighbour("LinkRouter") }

    private func neighbour(_ name: String) -> URL {
        psplit.deletingLastPathComponent().appendingPathComponent(name)
    }
}
