import AppKit

protocol IconApplier {
    func apply(_ picture: URL, to app: URL) throws
}

struct WorkspaceIconApplier: IconApplier {
    func apply(_ picture: URL, to app: URL) throws {
        guard let image = NSImage(contentsOf: picture) else {
            throw Problem("cannot read \(picture.path).")
        }
        guard NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) else {
            throw Problem("macOS refused to set the icon on \(app.path).")
        }
    }
}
