import Foundation

enum Handover: Equatable {
    enum ReasonToStartInstead: Equatable {
        case eventFailed(code: Int)
        case eventsNotAllowed(status: OSStatus)

        var text: String {
            switch self {
            case .eventFailed(let code): return "way1-error-\(code)-"
            case .eventsNotAllowed(let status): return "way1-not-allowed-\(status)-"
            }
        }
    }

    case sent(front: Bool)
    case sentWithoutAnswer(front: Bool)
    case startedInstead(ReasonToStartInstead, problem: String?, front: Bool)

    var way: String {
        switch self {
        case .sent, .sentWithoutAnswer: return "1"
        case .startedInstead: return "2"
        }
    }

    func outcome(afterAsking wasAsked: Bool) -> String {
        (wasAsked ? "asked-" : "") + outcome
    }

    private var outcome: String {
        switch self {
        case .sent(let front):
            return "sent-front-" + Handover.yesOrNo(front)
        case .sentWithoutAnswer(let front):
            return "sent-no-answer-in-3s-front-" + Handover.yesOrNo(front)
        case .startedInstead(let reason, let problem, let front):
            return reason.text + (problem.map { "failed-" + $0 } ?? "started-front-" + Handover.yesOrNo(front))
        }
    }

    private static func yesOrNo(_ value: Bool) -> String {
        value ? "yes" : "no"
    }
}
