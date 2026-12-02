import Foundation

enum Chrome {
    static let bundleIdentifier = "com.google.Chrome"
    static let teamIdentifier = "EQHXZ8M8AV"
    static let appFileName = "Google Chrome.app"
    static let versionKey = "KSVersion"
    static let withoutUpdaterSchedule = "--disable-updater-scheduler"
    static let withoutFirstRun = "--no-first-run"
    static let updaterToolPlace = "Library/Google/GoogleSoftwareUpdate/GoogleSoftwareUpdate.bundle/Contents/Helpers/ksadmin"

    static let developerIDApp = SigningRequirement.developerID(identifier: bundleIdentifier, team: teamIdentifier,
                                                               isCheckedStrictly: false)
    static let updaterTool = SigningRequirement.developerID(identifier: "ksadmin", team: teamIdentifier,
                                                            isCheckedStrictly: true)

    static func isVersion(_ text: String) -> Bool {
        text.wholeMatch(of: #/[0-9]{1,6}(\.[0-9]{1,6}){3}/#) != nil
    }
}
