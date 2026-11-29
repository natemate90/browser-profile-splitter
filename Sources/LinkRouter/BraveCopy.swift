import Foundation
import SplitterCore

struct BraveCopy: Equatable {
    let appPath: String
    let dataPath: String?

    var label: String {
        ((appPath as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    var shortName: String {
        dataPath == nil ? "Brave" : String(label.dropFirst(6))
    }

    static func usable(_ path: String, in places: RouterPlaces) -> BraveCopy? {
        guard path.hasPrefix("/") else { return nil }
        let clean = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
        if clean == places.installedBrave.path {
            return places.hasInstalledBrave ? BraveCopy(appPath: clean, dataPath: nil) : nil
        }
        let parts = clean as NSString
        guard parts.deletingLastPathComponent == places.appCopies.path,
              let profile = ProfileName(appFileName: parts.lastPathComponent),
              places.hasAppCopyAndOwnData(of: profile) else { return nil }
        return BraveCopy(appPath: clean, dataPath: places.dataFolder(of: profile).path)
    }

    static func named(_ profile: ProfileName, in places: RouterPlaces) -> BraveCopy? {
        usable(places.appCopy(of: profile).path, in: places)
    }

    static func installed(in places: RouterPlaces) -> [BraveCopy] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: places.appCopies.path)) ?? []
        var copies = files.compactMap { usable(places.appCopies.path + "/" + $0, in: places) }
        copies.sort { first, second in
            let order = first.shortName.caseInsensitiveCompare(second.shortName)
            if order == .orderedSame { return first.shortName < second.shortName }
            return order == .orderedAscending
        }
        var ordered: [BraveCopy] = []
        for profile in places.settings.profileOrder {
            if let index = copies.firstIndex(where: {
                $0.shortName.caseInsensitiveCompare(profile.text) == .orderedSame
            }) {
                ordered.append(copies.remove(at: index))
            }
        }
        return ordered + copies
    }
}
