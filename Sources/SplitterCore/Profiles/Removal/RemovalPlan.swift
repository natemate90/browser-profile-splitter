import Foundation

public struct RemovalPlan {
    public let profile: ProfileName
    public let dataFolder: URL?
    public let deletesData: Bool
    public let dataBytes: Int64?
    public let leftAlone: [LeftAloneItem]
    public let reasonsThatStopIt: [String]

    let identity = UUID()
    let items: [RemovableItem]

    public var placesToRemove: [URL] { items.map(\.place) }
    public var keptDataFolder: URL? { deletesData ? nil : dataFolder }
    public var hasNothingToRemove: Bool { items.isEmpty }
}
