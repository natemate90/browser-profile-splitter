import Foundation

public struct ShippedPrograms: Equatable {
    public let psplit: URL
    public let launcher: URL
    public let linkRouter: URL

    public init(psplit: URL, launcher: URL, linkRouter: URL) {
        self.psplit = psplit
        self.launcher = launcher
        self.linkRouter = linkRouter
    }
}
