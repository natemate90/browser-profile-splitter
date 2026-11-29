import Foundation

public enum LogoChange {
    case keep
    case replace(Logo)
    case remove
}

public struct IconRequest {
    public var name: ProfileName
    public var colour: IconColour?
    public var label: IconLabel?
    public var logo: LogoChange

    public init(name: ProfileName, colour: IconColour? = nil, label: IconLabel? = nil, logo: LogoChange = .keep) {
        self.name = name
        self.colour = colour
        self.label = label
        self.logo = logo
    }
}
