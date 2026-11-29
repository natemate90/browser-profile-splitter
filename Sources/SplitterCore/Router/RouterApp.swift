import Foundation

enum RouterApp {
    static let bundleIdentifier = "local.brave-profiles.link-router"
    static let name = "Brave Link Router"
    static let fileName = name + ".app"
    static let programName = "brave-link-router"
    static let folderPermissions = 0o755
    static let programPermissions = 0o755
    static let filePermissions = 0o644

    static let adHocSignature = SigningRequirement(text: "identifier \"\(bundleIdentifier)\"", isCheckedStrictly: true)

    static let codesign = URL(fileURLWithPath: "/usr/bin/codesign")
    static let launchServicesRegister = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework"
        + "/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister")

    static var facts: [String: Any] {
        [
            "CFBundleDevelopmentRegion": "en",
            "CFBundleDisplayName": name,
            "CFBundleExecutable": programName,
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": name,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSMinimumSystemVersion": "14.0",
            "LSUIElement": true,
            "NSAppleEventsUsageDescription": "Brave Link Router hands a clicked link to the Brave window you used last.",
            "CFBundleURLTypes": [webLinks],
            "CFBundleDocumentTypes": [
                pages(named: "HTML Document", ofType: "public.html"),
                pages(named: "XHTML document", ofType: "public.xhtml"),
            ],
            "NSUserActivityTypes": ["NSUserActivityTypeBrowsingWeb"],
        ]
    }

    static func contents(of app: URL) -> URL {
        app.appendingPathComponent("Contents", isDirectory: true)
    }

    static func programFolder(in app: URL) -> URL {
        contents(of: app).appendingPathComponent("MacOS", isDirectory: true)
    }

    static func resources(in app: URL) -> URL {
        contents(of: app).appendingPathComponent("Resources", isDirectory: true)
    }

    static func program(in app: URL) -> URL {
        programFolder(in: app).appendingPathComponent(programName)
    }

    static func sourceDigest(in app: URL) -> URL {
        resources(in: app).appendingPathComponent("built-from-sha256")
    }

    static func isBuilt(_ app: URL, from program: URL) -> Bool {
        guard let shipped = try? FileDigest.sha256(of: program) else { return false }
        return isRouter(app) && Files.firstLine(of: sourceDigest(in: app)) == shipped
    }

    static func isRouter(_ app: URL) -> Bool {
        Files.isFolderNotLink(app) && InfoPlist.text("CFBundleIdentifier", ofApp: app) == bundleIdentifier
    }

    static func requireRouterOrNothing(at app: URL) throws {
        guard Files.existsEvenAsLink(app) else { return }
        guard Files.isFolderNotLink(app) else {
            throw Problem("\"\(app.path)\" exists and is not an app folder. It is left alone.")
        }
        guard isRouter(app) else {
            throw Problem("\"\(app.path)\" exists and is not this router. It is left alone.")
        }
    }

    private static var webLinks: [String: Any] {
        [
            "CFBundleTypeRole": "Viewer",
            "CFBundleURLName": "Web site URL",
            "CFBundleURLSchemes": ["http", "https"],
        ]
    }

    private static func pages(named name: String, ofType type: String) -> [String: Any] {
        [
            "CFBundleTypeName": name,
            "CFBundleTypeRole": "Viewer",
            "LSTypeIsPackage": 0,
            "LSItemContentTypes": [type],
        ]
    }
}
