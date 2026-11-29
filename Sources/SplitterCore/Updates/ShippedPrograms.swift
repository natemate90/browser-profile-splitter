import Foundation

public struct ShippedPrograms: Equatable {
    public static let helpersFolderName = "Helpers"
    static let mainProgramFolderName = "MacOS"

    public let psplit: URL
    public let launcher: URL
    public let linkRouter: URL

    public init(psplit: URL, launcher: URL, linkRouter: URL) {
        self.psplit = psplit
        self.launcher = launcher
        self.linkRouter = linkRouter
    }

    public init(in folder: URL) {
        self.init(psplit: folder.appendingPathComponent("psplit"), launcher: folder.appendingPathComponent("Launcher"),
                  linkRouter: folder.appendingPathComponent("LinkRouter"))
    }

    public init(shippedWith program: URL) {
        let folder = program.deletingLastPathComponent()
        let helpers = folder.deletingLastPathComponent()
            .appendingPathComponent(ShippedPrograms.helpersFolderName, isDirectory: true)
        let isInAppBundle = folder.lastPathComponent == ShippedPrograms.mainProgramFolderName && Files.isFolder(helpers)
        self.init(in: isInAppBundle ? helpers : folder)
    }

    public static var ofThisProcess: ShippedPrograms {
        let program = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return ShippedPrograms(shippedWith: program.resolvingSymlinksInPath())
    }
}
