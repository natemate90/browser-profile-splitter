#if DEBUG
import Foundation
@testable import SplitterCore

final class StubSite: URLProtocol {
    enum Answer {
        case body(Data)
        case bodySayingItsLength(Data, length: Int)
        case status(Int)
        case moved(to: String, status: Int)

        static func page(_ text: String) -> Answer { .body(Data(text.utf8)) }
        static func moved(to target: String) -> Answer { .moved(to: target, status: 302) }
    }

    private static let lock = NSLock()
    private static var answers: [String: Answer] = [:]
    private static var asked: [String] = []

    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubSite.self]
        return configuration
    }

    static func serve(_ address: String, _ answer: Answer) {
        lock.lock()
        answers[address] = answer
        lock.unlock()
    }

    static func addressesAsked(holding key: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return asked.filter { $0.contains(key) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let address = request.url else { return }
        switch StubSite.answer(for: address.absoluteString) {
        case .body(let body):
            answer(address, status: 200, headers: [:], body: body)
        case .bodySayingItsLength(let body, let length):
            answer(address, status: 200, headers: ["Content-Length": String(length)], body: body)
        case .status(let status):
            answer(address, status: status, headers: [:], body: Data("no".utf8))
        case .moved(let target, let status):
            redirect(from: address, to: target, status: status)
        case nil:
            answer(address, status: 404, headers: [:], body: Data("gone".utf8))
        }
    }

    private static func answer(for address: String) -> Answer? {
        lock.lock()
        defer { lock.unlock() }
        asked.append(address)
        return answers[address]
    }

    private func redirect(from address: URL, to target: String, status: Int) {
        guard let place = URL(string: target),
              let response = HTTPURLResponse(url: address, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: ["Location": target]) else { return }
        client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: place), redirectResponse: response)
    }

    private func answer(_ address: URL, status: Int, headers: [String: String], body: Data) {
        guard let response = HTTPURLResponse(url: address, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: headers) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

struct StubbedSite {
    let key = UUID().uuidString.prefix(8).lowercased()

    var root: String { "site\(key).example" }
    var home: String { "https://\(root)" }
    var withWWW: String { "https://www.\(root)" }
    var otherSite: String { "https://other\(key).example" }

    var fetcher: HTTPSSiteFetcher {
        HTTPSSiteFetcher(stop: StopRequest(), configuration: StubSite.configuration)
    }

    var asked: [String] { StubSite.addressesAsked(holding: key) }

    func serve(_ address: String, _ answer: StubSite.Answer) {
        StubSite.serve(address, answer)
    }

    func servePicture(_ address: String, side: Int) throws {
        serve(address, .body(try TestPicture.png(width: side, height: side)))
    }
}
#endif
