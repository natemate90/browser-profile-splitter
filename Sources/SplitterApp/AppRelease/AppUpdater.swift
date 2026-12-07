import Combine

@MainActor
protocol AppUpdater: AnyObject {
    var checksDaily: Bool { get set }
    var canCheck: AnyPublisher<Bool, Never> { get }
    func checkNow()
}
