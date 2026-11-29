import Foundation

public struct NewProfile {
    public var name: ProfileName
    public var colour: IconColour
    public var label: IconLabel?
    public var newLogo: Logo?

    public init(name: ProfileName, colour: IconColour, label: IconLabel? = nil, newLogo: Logo? = nil) {
        self.name = name
        self.colour = colour
        self.label = label
        self.newLogo = newLogo
    }
}
