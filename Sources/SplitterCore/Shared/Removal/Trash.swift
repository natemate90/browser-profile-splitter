import Foundation

struct Trash {
    let can: TrashCan

    func remove(_ item: RemovableItem) -> RemovedItem {
        RemovedItem(place: item.place, outcome: outcome(ofRemoving: item))
    }

    private func outcome(ofRemoving item: RemovableItem) -> RemovalOutcome {
        guard item.isPresent else { return .alreadyGone }
        guard item.isOwnAndNoLink else { return .changedSinceListed }
        if let place = try? can.take(item.place) {
            return .movedToTrash(place)
        }
        return (try? FileManager.default.removeItem(at: item.place)) != nil ? .deletedForGood : .notRemoved
    }
}
