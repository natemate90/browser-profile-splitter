import Foundation

enum FolderSize {
    static func bytes(in folder: URL) -> Int64? {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        guard let entries = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return nil }
        let sizes = entries.compactMap { ($0 as? URL).flatMap { try? $0.resourceValues(forKeys: Set(keys)) } }
        return sizes.reduce(0) { $0 + Int64($1.totalFileAllocatedSize ?? 0) }
    }
}
