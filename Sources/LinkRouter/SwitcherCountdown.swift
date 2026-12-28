import Foundation

struct SwitcherCountdown {
    let seconds: TimeInterval
    private var used: TimeInterval = 0
    private(set) var isStopped = false

    init(seconds: TimeInterval) {
        self.seconds = seconds
    }

    var fractionLeft: Double {
        max(0, 1 - used / seconds)
    }

    var isOver: Bool {
        used >= seconds
    }

    mutating func pass(_ step: TimeInterval) {
        if !isStopped { used += step }
    }

    mutating func stop() {
        if !isOver { isStopped = true }
    }
}
