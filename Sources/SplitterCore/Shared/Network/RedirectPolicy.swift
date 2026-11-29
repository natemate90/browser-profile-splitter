import Foundation

enum RedirectPolicy {
    case refuseAll
    case follow(atMost: Int, onlyTo: (URL) -> Bool)

    static let statusesThatMoveAnAnswer = [301, 302, 303, 307, 308]

    func allows(_ response: HTTPURLResponse, to target: URL?, afterFollowing followed: Int) -> Bool {
        guard case .follow(let most, let isAllowed) = self, let target else { return false }
        return RedirectPolicy.statusesThatMoveAnAnswer.contains(response.statusCode) && followed < most && isAllowed(target)
    }
}
