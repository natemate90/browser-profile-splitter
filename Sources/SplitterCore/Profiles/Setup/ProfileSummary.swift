import Foundation

public enum ProfilePart: Equatable {
    case launcher
    case appCopy
    case dataFolder
}

public struct ProfileSummary: Equatable {
    public let name: ProfileName
    public let braveVersion: String?
    public let isRunning: Bool
    public let missingParts: [ProfilePart]

    public var isComplete: Bool { missingParts.isEmpty }
}
