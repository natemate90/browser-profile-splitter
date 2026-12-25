import Foundation

struct DockTile: Equatable {
    private static let addressIsAURL = 15

    let fields: NSDictionary

    init(fields: NSDictionary) {
        self.fields = fields
    }

    init(opening app: URL) {
        let address = URL(fileURLWithPath: app.path, isDirectory: true).absoluteString
        let file: NSDictionary = ["_CFURLString": address, "_CFURLStringType": DockTile.addressIsAURL]
        let data: NSDictionary = ["file-data": file]
        fields = ["tile-type": "file-tile", "tile-data": data]
    }

    var address: String? {
        let data = fields["tile-data"] as? NSDictionary
        return (data?["file-data"] as? NSDictionary)?["_CFURLString"] as? String
    }

    var place: String? {
        guard let address else { return nil }
        let app = address.hasPrefix("file:") ? URL(string: address) : URL(fileURLWithPath: address)
        return app?.resolvingSymlinksInPath().path
    }

    func opens(_ app: URL) -> Bool {
        place == app.resolvingSymlinksInPath().path
    }
}

protocol Dock {
    func appTiles() -> [DockTile]
    func replaceAppTiles(with tiles: [DockTile]) throws
}

struct MacDock: Dock {
    private static let settings = "com.apple.dock"
    private static let appTilesKey = "persistent-apps"
    private static let toolThatRestarts = URL(fileURLWithPath: "/usr/bin/killall")

    let tools: ToolRunner

    func appTiles() -> [DockTile] {
        CFPreferencesAppSynchronize(MacDock.settings as CFString)
        let stored = CFPreferencesCopyAppValue(MacDock.appTilesKey as CFString, MacDock.settings as CFString)
        return (stored as? [NSDictionary] ?? []).map { DockTile(fields: $0) }
    }

    func replaceAppTiles(with tiles: [DockTile]) throws {
        CFPreferencesSetAppValue(MacDock.appTilesKey as CFString, tiles.map(\.fields) as CFArray,
                                 MacDock.settings as CFString)
        guard CFPreferencesAppSynchronize(MacDock.settings as CFString) else {
            throw Problem("macOS refused to save the Dock's settings.")
        }
        let restart = try tools.run(MacDock.toolThatRestarts, ["Dock"])
        guard restart.exitStatus == 0 else {
            throw Problem("the Dock's settings were saved, but the Dock could not be restarted: \(restart.output)")
        }
    }
}
