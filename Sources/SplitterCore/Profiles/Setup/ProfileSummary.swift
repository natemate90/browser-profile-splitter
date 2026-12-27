import Foundation

public enum ProfilePart: Equatable {
    case launcher
    case appCopy
    case dataFolder
}

public enum CopyState: Equatable {
    case current
    case updateReady(version: String)
    case beingReplaced
}

public struct ProfileSummary: Equatable {
    public let name: ProfileName
    public let browser: Browser
    public let appVersion: String?
    public let isRunning: Bool
    public let missingParts: [ProfilePart]
    public let colour: IconColour?
    public let label: IconLabel?
    public let icon: URL?
    public let hasLogo: Bool
    public let iconChanged: Date?
    public let copyState: CopyState
    public let iconIsLost: Bool
    public let dockOpensTheCopy: Bool
    public let runsWithoutItsLauncher: Bool

    public var isComplete: Bool { missingParts.isEmpty }

    init(name: ProfileName, browser: Browser, appVersion: String?, isRunning: Bool, missingParts: [ProfilePart],
         colour: IconColour? = nil, label: IconLabel? = nil, icon: URL? = nil, hasLogo: Bool = false,
         iconChanged: Date? = nil, copyState: CopyState = .current, iconIsLost: Bool = false,
         dockOpensTheCopy: Bool = false, runsWithoutItsLauncher: Bool = false) {
        self.name = name
        self.browser = browser
        self.appVersion = appVersion
        self.isRunning = isRunning
        self.missingParts = missingParts
        self.colour = colour
        self.label = label
        self.icon = icon
        self.hasLogo = hasLogo
        self.iconChanged = iconChanged
        self.copyState = copyState
        self.iconIsLost = iconIsLost
        self.dockOpensTheCopy = dockOpensTheCopy
        self.runsWithoutItsLauncher = runsWithoutItsLauncher
    }

    public func hasNewerCopy(than earlier: ProfileSummary) -> Bool {
        Version.isNewer(appVersion.flatMap(Version.init), than: earlier.appVersion.flatMap(Version.init))
    }
}
