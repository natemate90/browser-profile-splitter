import Foundation

@MainActor
final class LongWork: ObservableObject {
    @Published private(set) var running: String?

    var isRunning: Bool { running != nil }

    var reasonToWait: String? {
        running.map { "\($0) is still running. Wait until it has finished." }
    }

    func begin(_ title: String) -> Bool {
        guard running == nil else { return false }
        running = title
        return true
    }

    func end() {
        running = nil
    }
}
