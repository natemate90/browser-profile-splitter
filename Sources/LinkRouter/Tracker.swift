import Foundation
import SplitterCore

final class Tracker {
    static let mostRecords = 16

    private let places: RouterPlaces
    private let lock = NSLock()
    private var records: [LiveBrave] = []
    private var savedPath: String?

    init(places: RouterPlaces) {
        self.places = places
    }

    func note(_ brave: LiveBrave) {
        lock.lock()
        records.removeAll { $0.pid == brave.pid }
        records.insert(brave, at: 0)
        if records.count > Tracker.mostRecords { records.removeLast(records.count - Tracker.mostRecords) }
        let changed = savedPath != brave.appPath
        savedPath = brave.appPath
        lock.unlock()
        if changed {
            try? SmallTextFile.replace(places.lastUsed, with: brave.appPath + "\n")
        }
    }

    func newestLive<Found>(_ check: (LiveBrave) -> Found?) -> Found? {
        lock.lock()
        let snapshot = records
        lock.unlock()
        for record in snapshot {
            if let found = check(record) { return found }
        }
        return nil
    }
}
