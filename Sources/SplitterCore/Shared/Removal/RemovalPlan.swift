import Foundation

public struct ProfileDataFolder: Equatable {
    public let profile: ProfileName
    public let folder: URL
    public let bytes: Int64?
}

public struct RemovalPlan {
    public enum Subject: Equatable {
        case profile(ProfileName, Browser)
        case everything
    }

    public let subject: Subject
    public let profileData: [ProfileDataFolder]
    public let deletesData: Bool
    public let keptSettings: [URL]
    public let deletedForGood: [URL]
    public let leftAlone: [LeftAloneItem]
    public let reasonsThatStopIt: [StopReason]
    public let needsWordThatAnotherBrowserIsTheDefault: Bool

    let identity = UUID()
    let items: [RemovableItem]

    public var movedToTrash: [URL] { items.map(\.place) }
    public var keptData: [ProfileDataFolder] { deletesData ? [] : profileData }
    public var hasNothingToRemove: Bool { items.isEmpty && deletedForGood.isEmpty }

    public func listsTheSame(as other: RemovalPlan) -> Bool {
        subject == other.subject && items == other.items && deletesData == other.deletesData
            && profileData.map(\.folder) == other.profileData.map(\.folder) && deletedForGood == other.deletedForGood
            && keptSettings == other.keptSettings
            && leftAlone == other.leftAlone && reasonsThatStopIt == other.reasonsThatStopIt
            && needsWordThatAnotherBrowserIsTheDefault == other.needsWordThatAnotherBrowserIsTheDefault
    }
}

public struct RemovalResult: Equatable {
    public let removed: [RemovedItem]
    public let notDeleted: [URL]
    public let reasonTheRouterStays: String?

    public var problemCount: Int {
        removed.filter(\.outcome.isProblem).count + notDeleted.count + (reasonTheRouterStays == nil ? 0 : 1)
    }
}
