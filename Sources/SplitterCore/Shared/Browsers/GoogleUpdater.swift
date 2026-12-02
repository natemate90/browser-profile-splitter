import Foundation

struct GoogleUpdater {
    enum Outcome: Equatable {
        case pointedAtInstalledChrome(String)
        case leftAlone(String)

        var sentence: String {
            switch self {
            case .pointedAtInstalledChrome(let sentence), .leftAlone(let sentence): return sentence
            }
        }
    }

    let locations: Locations
    let verifier: SignatureVerifier
    let tools: ToolRunner

    func pointAtInstalledChrome() -> Outcome {
        do {
            let version = try installedChromeVersion()
            let tool = try genuineUpdaterTool()
            let result = try tools.run(tool, registration(of: version))
            guard result.exitStatus == 0 else {
                return .leftAlone("Google's updater could not be pointed at \(chrome.path). ksadmin ended with status "
                    + "\(result.exitStatus): \(PrintableText.cleaned(result.output))")
            }
            return .pointedAtInstalledChrome("Google's updater now updates \(chrome.path), version \(version).")
        } catch {
            return .leftAlone("Google's updater was left as it is: \(error.localizedDescription)")
        }
    }

    private var chrome: URL { locations.installedChrome }

    private func installedChromeVersion() throws -> String {
        let installed = InstalledChrome(locations: locations, verifier: verifier)
        guard installed.isSignedAsChrome else {
            throw Problem("\(chrome.path) is missing or is not signed by Google as Chrome.")
        }
        guard let version = installed.version else {
            throw Problem("the version of \(chrome.path) cannot be read.")
        }
        return version
    }

    private func genuineUpdaterTool() throws -> URL {
        let tool = locations.googleUpdaterTool
        guard Files.isFileNotLink(tool) else {
            throw Problem("\(tool.path) is missing.")
        }
        try verifier.verify(tool, meeting: Chrome.updaterTool)
        return tool
    }

    private func registration(of version: String) -> [String] {
        [
            "--register", "--user-store", "--productid=\(Chrome.bundleIdentifier)", "--version=\(version)",
            "--xcpath=\(chrome.path)", "--version-path=\(InfoPlist.file(ofApp: chrome).path)",
            "--version-key=\(Chrome.versionKey)",
        ]
    }
}
