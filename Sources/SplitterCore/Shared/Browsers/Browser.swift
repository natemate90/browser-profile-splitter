import Foundation

public enum Browser: String, CaseIterable, Equatable {
    case brave
    case chrome

    public var name: String {
        switch self {
        case .brave: return "Brave"
        case .chrome: return "Chrome"
        }
    }

    public func title(of profile: ProfileName) -> String {
        "\(name) \(profile.text)"
    }

    public var howToGetIt: String {
        switch self {
        case .brave: return "Fetch Brave with an update first."
        case .chrome: return "Install Google Chrome in /Applications first."
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .brave: return Brave.bundleIdentifier
        case .chrome: return Chrome.bundleIdentifier
        }
    }

    var genuineApp: SigningRequirement {
        switch self {
        case .brave: return Brave.developerIDApp
        case .chrome: return Chrome.developerIDApp
        }
    }

    public var extraStartArguments: [String] {
        switch self {
        case .brave: return [Brave.withoutOwnUpdater]
        case .chrome: return [Chrome.withoutUpdaterSchedule, Chrome.withoutFirstRun]
        }
    }

    public func appFileName(of profile: ProfileName) -> String {
        "\(title(of: profile)).app"
    }

    public func profile(namedBy appFileName: String) -> ProfileName? {
        let start = name + " "
        guard appFileName.hasPrefix(start), appFileName.hasSuffix(".app") else { return nil }
        return ProfileName(String(appFileName.dropFirst(start.count).dropLast(".app".count)))
    }

    func isNamedLikeAProfileApp(_ appFileName: String) -> Bool {
        appFileName.hasPrefix(name + " ")
    }
}
