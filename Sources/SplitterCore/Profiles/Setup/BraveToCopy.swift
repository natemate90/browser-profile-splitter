import Foundation

struct BraveToCopy {
    let locations: Locations
    let bundleCheck: BraveBundleCheck

    func newestThatPassesItsSignatureCheck() throws -> CopySource {
        guard let source = CopySource.newestFirst(in: locations).first(where: passesItsSignatureCheck) else {
            throw Problem("no Brave app passed its signature check. Looked at \(locations.masterApp.path) "
                + "and \(locations.installedBrave.path). Fetch Brave with the updater first.")
        }
        return source
    }

    func icon(of source: CopySource) throws -> URL {
        let icon = source.app.appendingPathComponent("Contents/Resources/app.icns")
        guard Files.isFile(icon) else {
            throw Problem("Brave's icon was not found at \(icon.path).")
        }
        return icon
    }

    private func passesItsSignatureCheck(_ source: CopySource) -> Bool {
        (try? bundleCheck.requireGenuineBrave(at: source.app)) != nil
    }
}
