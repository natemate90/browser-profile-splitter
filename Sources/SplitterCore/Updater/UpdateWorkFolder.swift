import Foundation

final class UpdateWorkFolder {
    let folder: URL
    private let images: DiskImages
    private let messages: UpdaterMessages
    private var imageIsAttached = false

    init(in locations: Locations, images: DiskImages, messages: UpdaterMessages) throws {
        self.folder = locations.newUpdateWorkFolder()
        self.images = images
        self.messages = messages
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: false)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw UpdateStop.failed("could not create a private temp folder.")
        }
    }

    var image: URL { folder.appendingPathComponent(Brave.diskImageFileName) }
    var mountPoint: URL { UpdateWorkFolder.mountPoint(in: folder) }

    static func mountPoint(in folder: URL) -> URL {
        folder.appendingPathComponent("mnt", isDirectory: true)
    }

    func attachImage() throws -> URL {
        guard images.attachReadOnly(image, at: mountPoint) else {
            throw UpdateStop.failed("check failed: disk image (macOS could not open the downloaded image).")
        }
        imageIsAttached = true
        return mountPoint.appendingPathComponent(Brave.appFileName, isDirectory: true)
    }

    func discard() {
        if imageIsAttached {
            guard images.detach(mountPoint) else {
                return messages.warn("Warning: the disk image at \(mountPoint.path) could not be unmounted.")
            }
            imageIsAttached = false
        }
        UpdateWorkFolder.remove(folder, messages)
    }

    static func discardLeftovers(in locations: Locations, images: DiskImages, messages: UpdaterMessages) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: locations.updateWork.path)) ?? []
        for name in names.sorted() where name.hasPrefix(Locations.updateWorkFolderStart) {
            let leftover = locations.updateWork.appendingPathComponent(name, isDirectory: true)
            if Files.isFolder(mountPoint(in: leftover)) {
                images.detachByForce(mountPoint(in: leftover))
            }
            remove(leftover, messages)
        }
    }

    private static func remove(_ folder: URL, _ messages: UpdaterMessages) {
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            messages.record("Could not remove \(folder.path). You can delete it by hand.")
        }
    }
}
