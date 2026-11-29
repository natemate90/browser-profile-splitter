import Foundation
@testable import LinkRouter
@testable import SplitterCore
@testable import SplitterTestSupport

final class RouterScene {
    let scene: ProfileScene
    let locations: Locations
    let places: RouterPlaces

    init() throws {
        scene = try ProfileScene()
        let root = scene.root.standardizedFileURL
        locations = Locations(home: root.appendingPathComponent("home", isDirectory: true),
                              systemApplications: root.appendingPathComponent("Applications", isDirectory: true))
        places = RouterPlaces(locations: locations)
    }

    var plainBrave: BraveCopy { BraveCopy(appPath: locations.installedBrave.path, dataPath: nil) }

    func remove() {
        scene.remove()
    }

    func name(_ text: String) throws -> ProfileName {
        try scene.name(text)
    }

    @discardableResult
    func makeProfile(_ text: String) throws -> BraveCopy {
        let profile = try name(text)
        try scene.makeBrave(at: locations.appCopy(of: profile), version: ProfileScene.masterVersion)
        try FileManager.default.createDirectory(at: locations.data(of: profile), withIntermediateDirectories: true)
        return copy(text)
    }

    func makePlainBrave() throws {
        try scene.makeBrave(at: locations.installedBrave, version: ProfileScene.masterVersion)
    }

    func copy(_ text: String) -> BraveCopy {
        BraveCopy(appPath: locations.appCopies.path + "/Brave \(text).app", dataPath: locations.profileData.path + "/\(text)")
    }

    func writeSetting(_ name: String, _ text: String) throws {
        try scene.write(text, to: places.folder.appendingPathComponent(name))
    }

    func text(of file: URL) -> String? {
        scene.text(of: file)
    }
}
