import Foundation

public struct NewProfile {
    public var name: ProfileName
    public var browser: Browser
    public var colour: IconColour
    public var label: IconLabel?
    public var newLogo: Logo?
    public var usesExistingData: Bool

    public init(name: ProfileName, browser: Browser = .brave, colour: IconColour, label: IconLabel? = nil,
                newLogo: Logo? = nil, usesExistingData: Bool = false) {
        self.name = name
        self.browser = browser
        self.colour = colour
        self.label = label
        self.newLogo = newLogo
        self.usesExistingData = usesExistingData
    }
}
