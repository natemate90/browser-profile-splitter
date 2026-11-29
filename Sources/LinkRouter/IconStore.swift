import AppKit
import SplitterCore

@MainActor
enum IconStore {
    private static var cache: [String: NSImage] = [:]

    static func picture(_ path: String) -> NSImage? {
        guard let info = try? FileManager.default.attributesOfItem(atPath: path),
              info[.type] as? FileAttributeType == .typeRegular,
              let size = info[.size] as? NSNumber, size.intValue <= 16 * 1024 * 1024 else {
            return nil
        }
        let changed = (info[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let key = path + "|\(changed)|\(size.intValue)"
        if let known = cache[key] { return known }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 256
        ]
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = NSImage(cgImage: small, size: NSSize(width: 64, height: 64))
        cache[key] = image
        return image
    }

    static func icon(for copy: BraveCopy, in places: RouterPlaces) -> NSImage {
        if copy.dataPath != nil, let profile = ProfileName(copy.shortName),
           let custom = picture(places.icon(of: profile).path) {
            return custom
        }
        return NSWorkspace.shared.icon(forFile: copy.appPath)
    }
}
