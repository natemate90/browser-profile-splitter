import Foundation

public struct Logo {
    let png: Data
    public let note: String
}

public enum LogoSearchOutcome {
    case found(Logo)
    case nothingSuitable(reason: String)
}
