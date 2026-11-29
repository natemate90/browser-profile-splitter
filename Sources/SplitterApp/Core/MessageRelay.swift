import Foundation
import SplitterCore

final class MessageRelay {
    private let show: @MainActor (OperationMessage) -> Void
    private let lock = NSLock()
    private var percentShown: Int?

    init(showingOnTheMainThread show: @escaping @MainActor (OperationMessage) -> Void) {
        self.show = show
    }

    func send(_ message: OperationMessage) {
        guard isWorthShowing(message) else { return }
        DispatchQueue.main.async { [show] in
            MainActor.assumeIsolated { show(message) }
        }
    }

    private func isWorthShowing(_ message: OperationMessage) -> Bool {
        guard case .downloaded(let bytes, let total) = message, total > 0 else { return true }
        let percent = bytes * 100 / total
        lock.lock()
        defer { lock.unlock() }
        guard percent != percentShown else { return false }
        percentShown = percent
        return true
    }
}
