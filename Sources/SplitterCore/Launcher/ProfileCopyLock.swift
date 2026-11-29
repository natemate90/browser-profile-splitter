import Foundation

struct ProfileCopyLock {
    static let secondsUntilStale: TimeInterval = 600

    private let folder: URL

    static func take(at folder: URL, now: Date) -> ProfileCopyLock? {
        removeIfStale(folder, now: now)
        guard mkdir(folder.path, 0o700) == 0 else { return nil }
        return ProfileCopyLock(folder: folder)
    }

    func release() {
        rmdir(folder.path)
    }

    private static func removeIfStale(_ folder: URL, now: Date) {
        guard let lastChange = Files.lastChange(of: folder),
              now.timeIntervalSince(lastChange) > secondsUntilStale else { return }
        rmdir(folder.path)
    }
}
