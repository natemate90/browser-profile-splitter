import Foundation

struct RemovableItem: Equatable {
    enum Kind: String {
        case folder
        case file
    }

    let place: URL
    let parent: URL
    let kind: Kind

    init(_ name: String, in parent: URL, _ kind: Kind) {
        place = parent.appendingPathComponent(name, isDirectory: kind == .folder)
        self.parent = parent
        self.kind = kind
    }

    var isPresent: Bool { Files.existsEvenAsLink(place) }
    var isFound: Bool { isPresent && isSpelledAsOnDisk }

    var isSpelledAsOnDisk: Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? []
        return names.contains(place.lastPathComponent)
    }

    var isOwnAndNoLink: Bool {
        guard Files.isOwnFolderNotLink(parent), Files.hasNoLinkOnItsPath(parent), isSpelledAsOnDisk else { return false }
        return kind == .folder ? Files.isOwnFolderNotLink(place) : Files.isOwnFileNotLink(place)
    }

    var leftAlone: LeftAloneItem {
        LeftAloneItem(place: place, reason: "a link, not yours, or not a plain \(kind.rawValue)")
    }
}
