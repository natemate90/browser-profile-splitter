import Foundation

struct Locations {
    let home: URL
    let systemApplications: URL

    init(home: URL, systemApplications: URL = URL(fileURLWithPath: "/Applications", isDirectory: true)) {
        self.home = home
        self.systemApplications = systemApplications
    }

    static var ofCurrentUser: Locations {
        Locations(home: FileManager.default.homeDirectoryForCurrentUser)
    }

    var base: URL { folder("Library/Application Support/BraveProfiles", in: home) }
    var installedBrave: URL { folder(Brave.appFileName, in: systemApplications) }

    var appCopies: URL { folder("apps.noindex", in: base) }
    var profileData: URL { folder("data", in: base) }
    var icons: URL { folder("icons", in: base) }
    var master: URL { folder("master.noindex", in: base) }
    var masterApp: URL { folder(Brave.appFileName, in: master) }
    var retiredCopies: URL { folder("previous.noindex", in: base) }
    var notices: URL { folder("notices", in: base) }
    var copyUpdateLock: URL { folder("update.lock", in: base) }

    var launcherLog: URL { base.appendingPathComponent("launcher.log") }
    var updateLog: URL { base.appendingPathComponent("update.log") }
    var updateStatus: URL { base.appendingPathComponent("update-status") }
    var updater: URL { base.appendingPathComponent("brave-profile-update.sh") }

    func appCopy(of profile: ProfileName) -> URL {
        folder(profile.appFileName, in: appCopies)
    }

    func incomingCopy(of profile: ProfileName, madeByProcess processID: Int32) -> URL {
        folder("\(incomingCopyPrefix(of: profile))\(processID).app", in: appCopies)
    }

    func incomingCopyPrefix(of profile: ProfileName) -> String {
        ".incoming-\(profile.text)-"
    }

    func retiredCopy(of profile: ProfileName, at time: Date) -> URL {
        folder("Brave \(profile.text) \(Timestamp.compact(time)).app", in: retiredCopies)
    }

    func data(of profile: ProfileName) -> URL {
        folder(profile.text, in: profileData)
    }

    func icon(of profile: ProfileName) -> URL {
        icons.appendingPathComponent(profile.text + ".png")
    }

    func notice(_ stampName: String) -> URL {
        notices.appendingPathComponent(stampName)
    }

    private func folder(_ name: String, in parent: URL) -> URL {
        parent.appendingPathComponent(name, isDirectory: true)
    }
}
