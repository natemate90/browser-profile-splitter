import Foundation

struct SwitcherProof: Equatable {
    static let fadeSeconds = 0.12
    static let tickSeconds = 0.25
    static let textDelay = 0.2
    static let textSeconds = 0.15
    static let restSeconds = 0.6

    let elapsed: TimeInterval
    let reducesMotion: Bool

    var fade: Double {
        progress(from: 0, over: SwitcherProof.fadeSeconds)
    }

    var tickDrawn: Double {
        let left = 1 - progress(from: 0, over: SwitcherProof.tickSeconds)
        return 1 - left * left
    }

    var textShown: Double {
        progress(from: SwitcherProof.textDelay, over: SwitcherProof.textSeconds)
    }

    var isOver: Bool {
        elapsed >= SwitcherProof.tickSeconds + SwitcherProof.restSeconds
    }

    private func progress(from start: TimeInterval, over length: TimeInterval) -> Double {
        if reducesMotion { return 1 }
        return max(0, min(1, (elapsed - start) / length))
    }
}
