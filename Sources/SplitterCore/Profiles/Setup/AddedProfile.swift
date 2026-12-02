import Foundation

public struct AddedProfile {
    public let name: ProfileName
    public let browser: Browser
    public let launcher: URL
    public let dataFolder: URL
    public let label: IconLabel
    public let reasonTheIconWasNotMade: String?
    public let wasOpened: Bool
}
