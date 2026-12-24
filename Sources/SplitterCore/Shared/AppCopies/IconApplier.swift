import AppKit

protocol IconApplier {
    func apply(_ picture: URL, to app: URL) throws
    func hasIcon(_ app: URL) -> Bool
}

struct WorkspaceIconApplier: IconApplier {
    static let nameOfIconFile = "Icon\r"

    func apply(_ picture: URL, to app: URL) throws {
        guard let image = NSImage(contentsOf: picture) else {
            throw Problem("cannot read \(picture.path).")
        }
        guard NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) else {
            throw Problem("macOS refused to set the icon on \(app.path).")
        }
    }

    func hasIcon(_ app: URL) -> Bool {
        Files.isFile(app.appendingPathComponent(WorkspaceIconApplier.nameOfIconFile))
    }
}
