import Foundation
import Testing
@testable import SplitterCore
@testable import SplitterTestSupport

@Suite struct AppReleaseTests {
    private struct FixedAnswer: Fetcher {
        let text: String

        func smallAnswer(from address: URL, atMost limit: Int) throws -> Data {
            guard address.absoluteString == AppRelease.checkAddress else {
                throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
            }
            return Data(text.utf8)
        }

        func download(_ address: URL, to file: URL, atMost limit: Int, progress: @escaping (Int) -> Void) throws {
            throw FetchFailure.noAnswer(reason: FetchReason.hostNotFound)
        }
    }

    private func newerVersion(answer: String) throws -> String? {
        try AppRelease(fetcher: FixedAnswer(text: answer)).newerVersion(than: "0.9.0")
    }

    @Test func onlyAHigherVersionIsNewer() throws {
        #expect(try newerVersion(answer: #"{"tag_name": "v0.10.0", "draft": false}"#) == "0.10.0")
        #expect(try newerVersion(answer: #"{"tag_name": "v0.9.0"}"#) == nil)
        #expect(try newerVersion(answer: #"{"tag_name": "v0.8.9"}"#) == nil)
    }

    @Test(arguments: ["", "no JSON", "{}", #"{"tag_name": "1.0.0"}"#, #"{"tag_name": "v1.0.0 now"}"#])
    func anUnreadableAnswerIsRefused(answer: String) {
        #expect(throws: Problem.self) { try newerVersion(answer: answer) }
    }

    @Test func noAnswerIsExplained() {
        #expect(throws: Problem.self) { try AppRelease(fetcher: NoFetcher()).newerVersion() }
    }
}
