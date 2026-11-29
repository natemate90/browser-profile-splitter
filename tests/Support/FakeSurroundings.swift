#if DEBUG
import Foundation
@testable import SplitterCore

struct FolderTrash: TrashCan {
    let folder: URL

    func take(_ item: URL) throws -> URL {
        guard Files.isFolderNotLink(folder) else { throw Problem("the fake Trash is missing.") }
        var place = folder.appendingPathComponent(item.lastPathComponent)
        var attempt = 1
        while Files.existsEvenAsLink(place) {
            attempt += 1
            place = folder.appendingPathComponent("\(attempt) \(item.lastPathComponent)")
        }
        try FileManager.default.moveItem(at: item, to: place)
        return place
    }
}

struct NoFetcher: Fetcher {
    func smallAnswer(from address: URL, atMost limit: Int) throws -> Data {
        throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
    }

    func download(_ address: URL, to file: URL, atMost limit: Int, progress: @escaping (Int) -> Void) throws {
        throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
    }
}

extension RemovalPlan {
    var placesToRemove: [URL] { movedToTrash }
    var dataFolder: URL? { profileData.first?.folder }
    var dataBytes: Int64? { profileData.first?.bytes }
    var keptDataFolder: URL? { keptData.first?.folder }
}

enum OwnThread {
    static func run(after seconds: TimeInterval, _ work: @escaping () -> Void) {
        Thread.detachNewThread {
            Thread.sleep(forTimeInterval: seconds)
            work()
        }
    }
}
#endif
