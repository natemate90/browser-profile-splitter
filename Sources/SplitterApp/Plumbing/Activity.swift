import Foundation
import SplitterCore

@MainActor
final class Activity: ObservableObject {
    typealias Work<Outcome> = (_ messages: @escaping MessageSink, _ stop: StopRequest) throws -> Outcome

    @Published private(set) var isBusy = false
    @Published private(set) var step: String?
    @Published private(set) var fractionDownloaded: Double?
    @Published private(set) var warnings: [String] = []
    @Published private(set) var problem: String?
    private(set) var wasStopped = false

    private let longWork: LongWork?
    private var stop: StopRequest?

    init(longWork: LongWork? = nil) {
        self.longWork = longWork
    }

    func run<Outcome>(_ title: String, _ work: @escaping Work<Outcome>) async -> Outcome? {
        guard !isBusy, longWork?.begin(title) ?? true else {
            problem = longWork?.reasonToWait ?? "\(title) is still running. Wait until it has finished."
            return nil
        }
        let stop = begin()
        defer { end() }
        let (messages, sink) = AsyncStream<OperationMessage>.makeStream()
        let job = Task.detached(priority: .userInitiated) { () throws -> Outcome in
            defer { sink.finish() }
            return try work({ _ = sink.yield($0) }, stop)
        }
        for await message in messages { show(message) }
        do {
            return try await job.value
        } catch {
            problem = wasStopped ? nil : PlainText.sentence(error)
            return nil
        }
    }

    func read<Outcome>(_ work: @escaping () throws -> Outcome) async -> Outcome? {
        do {
            return try await Blocking.run(work)
        } catch {
            problem = PlainText.sentence(error)
            return nil
        }
    }

    func stopWork() {
        guard isBusy else { return }
        wasStopped = true
        stop?.request()
    }

    func refuse(_ reason: String) {
        problem = PlainText.sentence(reason)
    }

    func dismissProblem() {
        problem = nil
    }

    private func begin() -> StopRequest {
        let stop = StopRequest()
        self.stop = stop
        isBusy = true
        wasStopped = false
        problem = nil
        warnings = []
        return stop
    }

    private func end() {
        longWork?.end()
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
            let percent = total > 0 ? min(100, bytes * 100 / total) : 0
            let fraction = Double(percent) / 100
            if fraction != fractionDownloaded { fractionDownloaded = fraction }
        }
    }
}
