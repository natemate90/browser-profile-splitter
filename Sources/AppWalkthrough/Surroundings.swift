import AppKit
import Foundation

enum Place {
    static let profile = "Walkthrough Test"
    static let appIdentifier = "io.github.natemate90.browser-profile-splitter"
    static let routerIdentifier = "local.brave-profiles.link-router"
    static let dailyCheckLabel = "local.brave-profiles.update"
    static let installedApp = URL(fileURLWithPath: "/Applications/Browser Profile Splitter.app")

    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let permission = home.appendingPathComponent(".walkthrough-allowed")
    static let base = home.appendingPathComponent("Library/Application Support/BraveProfiles")
    static let launcher = home.appendingPathComponent("Applications/Brave \(profile).app")
    static let appCopy = base.appendingPathComponent("apps.noindex/Brave \(profile).app")
    static let data = base.appendingPathComponent("data/\(profile)")
    static let marker = data.appendingPathComponent("walkthrough-marker")
    static let iconFiles = ["png", "colour"].map { base.appendingPathComponent("icons/\(profile).\($0)") }
    static let trash = home.appendingPathComponent(".Trash")

    static let router = base.appendingPathComponent("router")
    static let switcherSeconds = router.appendingPathComponent("switcher-seconds")
    static let order = router.appendingPathComponent("order")
    static let rules = router.appendingPathComponent("rules")
    static let lastClick = router.appendingPathComponent("last-click")
    static let routerFiles = [switcherSeconds, order, rules, lastClick, router.appendingPathComponent("last-used"),
                              router.appendingPathComponent("default-copy")]
    static let routerApp = home.appendingPathComponent("Applications/Brave Link Router.app")

    static let csvFolder = home.appendingPathComponent("\(profile) CSV")
    static let exportedName = "Link rules"
    static let exportedRules = csvFolder.appendingPathComponent("\(exportedName).csv")
    static let badRules = csvFolder.appendingPathComponent("Bad rules.csv")

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    static func canBePutBack(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return true }
        return attributes[.type] as? FileAttributeType == .typeRegular && bytes(of: url) != nil
    }

    static func bytes(of url: URL) -> Data? {
        try? Data(contentsOf: url)
    }

    static func putBack(_ bytes: Data?, to url: URL) throws {
        if let bytes {
            try bytes.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } else if exists(url) {
            try FileManager.default.removeItem(at: url)
        }
    }

    static func contents(of url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }
}

enum TestRule {
    static let domain = "walkthrough.example"
    static let typedSite = "typed.\(domain)"
    static let site = "first.\(domain)"
    static let secondSite = "second.\(domain)"

    static func line(_ site: String, _ profiles: String...) -> String {
        (["site", site] + profiles).joined(separator: "\t")
    }

    static func stored() -> [String] {
        (Place.contents(of: Place.rules) ?? "").split(separator: "\n").map(String.init)
    }
}

enum Machine {
    static func dailyCheckIsLoaded() -> Bool {
        run("/bin/launchctl", ["list"]).contains(Place.dailyCheckLabel)
    }

    static func run(_ tool: String, _ arguments: [String]) -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    static func profileBraveCopies() -> [NSRunningApplication] {
        let places = [Place.appCopy, Place.launcher, ChromePlace.appCopy, ChromePlace.launcher].map(\.path)
        return NSWorkspace.shared.runningApplications.filter { app in
            guard let path = app.bundleURL?.path else { return false }
            return places.contains { path.hasPrefix($0) }
        }
    }

    static func running(at app: URL) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleURL?.standardizedFileURL.path == app.path }
    }

    static func quitProfileBraveCopies() {
        let copies = profileBraveCopies()
        copies.forEach { $0.terminate() }
        if !waitUntil(15, { copies.allSatisfy(\.isTerminated) }) {
            copies.forEach { $0.forceTerminate() }
            _ = waitUntil(10) { copies.allSatisfy(\.isTerminated) }
        }
    }

    static func quitRouter() {
        guard let router = running(Place.routerIdentifier) else { return }
        router.terminate()
        _ = waitUntil(10) { router.isTerminated }
    }

    static func running(_ identifier: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: identifier).first
    }

    static func removeWhatTheTestMade() {
        let chrome = [ChromePlace.launcher, ChromePlace.appCopy, ChromePlace.data] + ChromePlace.leftovers
        let folders = [Place.launcher, Place.appCopy, Place.data, Place.csvFolder] + Place.iconFiles + chrome
        folders.forEach { try? FileManager.default.removeItem(at: $0) }
        let trashed = (try? FileManager.default.contentsOfDirectory(at: Place.trash, includingPropertiesForKeys: nil)) ?? []
        trashed.filter { [Place.profile, ChromePlace.profile].contains(where: $0.lastPathComponent.contains) }
            .forEach { try? FileManager.default.removeItem(at: $0) }
    }
}
