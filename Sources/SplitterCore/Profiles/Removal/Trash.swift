import Foundation

struct Trash {
    let locations: Locations
    let stamp: String

    func remove(_ item: RemovableItem) -> RemovalOutcome {
        guard item.isPresent else { return .alreadyGone }
        guard item.isOwnAndNoLink else { return .changedSinceListed }
        let target = freePlace(for: item)
        if Files.isOwnFolderNotLink(locations.trash), (try? FileManager.default.moveItem(at: item.place, to: target)) != nil {
            return .movedToTrash(target)
        }
        return (try? FileManager.default.removeItem(at: item.place)) != nil ? .deletedForGood : .notRemoved
    }

    func name(for item: RemovableItem) -> String {
        let words = wordsNaming(item.place).replacingOccurrences(of: "/", with: " ")
        let isApp = words.hasSuffix(".app")
        return "BraveProfiles \(isApp ? String(words.dropLast(".app".count)) : words) \(stamp)\(isApp ? ".app" : "")"
    }

    private func wordsNaming(_ place: URL) -> String {
        if place.path.hasPrefix(locations.base.path + "/") {
            return String(place.path.dropFirst(locations.base.path.count + 1))
        }
        if place.path.hasPrefix(locations.launchers.path + "/") {
            return "launcher " + place.path.dropFirst(locations.launchers.path.count + 1)
        }
        return place.lastPathComponent
    }

    private func freePlace(for item: RemovableItem) -> URL {
        let name = name(for: item)
        var target = locations.trash.appendingPathComponent(name)
        var attempt = 1
        while Files.existsEvenAsLink(target) {
            attempt += 1
            target = locations.trash.appendingPathComponent("\(attempt) \(name)")
        }
        return target
    }
}
