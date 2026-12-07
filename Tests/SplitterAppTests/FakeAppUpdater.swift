import Combine
@testable import SplitterApp

@MainActor
final class FakeAppUpdater: AppUpdater {
    var checksDaily = true
    var checksAsked = 0
    let checkIsPossible = CurrentValueSubject<Bool, Never>(true)

    var canCheck: AnyPublisher<Bool, Never> { checkIsPossible.eraseToAnyPublisher() }

    func checkNow() {
        checksAsked += 1
    }
}
