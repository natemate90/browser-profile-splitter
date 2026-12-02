import Foundation

struct BrowserToCopy {
    let browser: Browser
    let locations: Locations
    let bundleCheck: BrowserBundleCheck

    func newestThatPassesItsSignatureCheck() throws -> CopySource {
        let sources = CopySource.newestFirst(of: browser, in: locations)
        guard let source = sources.first(where: passesItsSignatureCheck) else {
            throw Problem(nothingToCopy)
        }
        return source
    }

    func icon(of source: CopySource) throws -> URL {
        let icon = source.app.appendingPathComponent("Contents/Resources/app.icns")
        guard Files.isFile(icon) else {
            throw Problem("\(browser.name)'s icon was not found at \(icon.path).")
        }
        return icon
    }

    private var nothingToCopy: String {
        switch browser {
        case .brave:
            return "no Brave app passed its signature check. Looked at \(locations.masterApp.path) "
                + "and \(locations.installedBrave.path). Fetch Brave with the updater first."
        case .chrome:
            return "no Chrome app passed its signature check. Looked at \(locations.installedChrome.path). "
                + browser.howToGetIt
        }
    }

    private func passesItsSignatureCheck(_ source: CopySource) -> Bool {
        (try? bundleCheck.requireGenuine(browser, at: source.app)) != nil
    }
}
