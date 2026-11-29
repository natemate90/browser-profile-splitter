import Foundation

protocol TrashCan {
    func take(_ item: URL) throws -> URL
}

struct SystemTrash: TrashCan {
    func take(_ item: URL) throws -> URL {
        var place: NSURL?
        try FileManager.default.trashItem(at: item, resultingItemURL: &place)
        return place as URL? ?? usualPlace(of: item)
    }

    private func usualPlace(of item: URL) -> URL {
        let trash = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
        return trash?.appendingPathComponent(item.lastPathComponent) ?? item
    }
}
