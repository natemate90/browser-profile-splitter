import Foundation
import SplitterCore

@MainActor
final class Activity: ObservableObject {
    typealias Work<Outcome> = (_ messages: @escaping MessageSink, _ stop: StopRequest) throws -> Outcome

    private(set) static var runningCount = 0

    @Published private(set) var isBusy = false
    @Published private(set) var step: String?
    @Published private(set) var fractionDownloaded: Double?
    @Published private(set) var warnings: [String] = []
    @Published var problem: String?

    private var stop: StopRequest?

    func run<Outcome>(_ work: @escaping Work<Outcome>) async -> Outcome? {
        guard !isBusy else {
            problem = "Something else is still running here. Wait until it has finished."
            return nil
        }
        let stop = begin()
        let messages = MessageRelay { [weak self] in self?.show($0) }
        let result = await Background.result { try work(messages.send, stop) }
        end()
        switch result {
        case .success(let outcome):
            return outcome
        case .failure(let error):
            problem = PlainText.sentence(error)
            return nil
        }
    }

    func cancel() {
        stop?.request()
    }

    func fail(_ reason: String) {
        problem = PlainText.sentence(reason)
    }

    func forgetMessages() {
        problem = nil
        warnings = []
    }

    private func begin() -> StopRequest {
        let stop = StopRequest()
        self.stop = stop
        isBusy = true
        step = nil
        fractionDownloaded = nil
        forgetMessages()
        Activity.runningCount += 1
        return stop
    }

    private func end() {
        Activity.runningCount -= 1
        isBusy = false
        step = nil
        fractionDownloaded = nil
        stop = nil
    }

    private func show(_ message: OperationMessage) {
        switch message {
        case .note(let text):
            step = text
            fractionDownloaded = nil
        case .warning(let text):
            warnings.append(text)
        case .downloaded(let bytes, let total):
            fractionDownloaded = total > 0 ? min(1, Double(bytes) / Double(total)) : nil
        }
    }
}
