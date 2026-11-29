import Foundation

struct UpdaterSystem {
    let userID: uid_t
    let now: () -> Date
    let pause: (Int) throws -> Void
    let freeBytes: (URL) -> Int?

    static func onThisMac(stoppingOn stop: StopRequest) -> UpdaterSystem {
        UpdaterSystem(userID: getuid(), now: Date.init, pause: stop.pause, freeBytes: freeBytesOnVolume)
    }

    private static func freeBytesOnVolume(holding folder: URL) -> Int? {
        try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
    }
}
