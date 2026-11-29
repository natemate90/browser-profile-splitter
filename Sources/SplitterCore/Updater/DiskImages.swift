import Foundation

struct DiskImages {
    static let hdiutil = URL(fileURLWithPath: "/usr/bin/hdiutil")

    let tools: ToolRunner

    func attachReadOnly(_ image: URL, at mountPoint: URL) -> Bool {
        succeeds(["attach", "-readonly", "-nobrowse", "-noautoopen", "-quiet", "-mountpoint", mountPoint.path, image.path])
    }

    func detach(_ mountPoint: URL) -> Bool {
        succeeds(["detach", mountPoint.path, "-quiet"]) || detachByForce(mountPoint)
    }

    @discardableResult
    func detachByForce(_ mountPoint: URL) -> Bool {
        succeeds(["detach", mountPoint.path, "-force", "-quiet"])
    }

    private func succeeds(_ arguments: [String]) -> Bool {
        (try? tools.run(DiskImages.hdiutil, arguments))?.exitStatus == 0
    }
}
