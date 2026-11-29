import Foundation

struct HTTPSFetcher: Fetcher {
    struct TimeLimits {
        let withoutData: TimeInterval
        let inTotal: TimeInterval

        static let forSmallAnswers = TimeLimits(withoutData: 20, inTotal: 60)
        static let forDownloads = TimeLimits(withoutData: 120, inTotal: 3_600)
    }

    private let stop: StopRequest
    private let configuration: URLSessionConfiguration

    init(stop: StopRequest, configuration: URLSessionConfiguration = .ephemeral) {
        self.stop = stop
        self.configuration = configuration
    }

    func smallAnswer(from address: URL, atMost limit: Int) throws -> Data {
        var answer = Data()
        try transfer(from: address, atMost: limit, within: .forSmallAnswers) { answer.append($0) }
        return answer
    }

    func download(_ address: URL, to file: URL, atMost limit: Int, progress: @escaping (Int) -> Void) throws {
        let handle = try newFile(at: file)
        defer { try? handle.close() }
        var pace = DownloadPace(startingAt: Date())
        var written = 0
        try transfer(from: address, atMost: limit, within: .forDownloads) { bytes in
            try handle.write(contentsOf: bytes)
            written += bytes.count
            progress(written)
            if pace.isTooSlow(after: bytes.count, at: Date()) {
                throw FetchFailure.noAnswer(reason: FetchReason.tookTooLong)
            }
        }
    }

    func privateSession(within limits: TimeLimits, reportingTo delegate: URLSessionDataDelegate) -> URLSession {
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = limits.withoutData
        configuration.timeoutIntervalForResource = limits.inTotal
        return URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    private func transfer(from address: URL, atMost limit: Int, within limits: TimeLimits,
                          receive: @escaping (Data) throws -> Void) throws {
        guard address.scheme == "https" else {
            throw FetchFailure.noAnswer(reason: FetchReason.notHTTPS)
        }
        try stop.check()
        let transfer = Transfer(limit: limit, receive: receive)
        let session = privateSession(within: limits, reportingTo: transfer)
        defer { session.finishTasksAndInvalidate() }
        let task = session.dataTask(with: address)
        try stop.cancelling(with: task.cancel) {
            task.resume()
            transfer.waitUntilItEnds()
        }
        try transfer.requireSuccess()
    }

    private func newFile(at file: URL) throws -> FileHandle {
        let descriptor = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw FetchFailure.noAnswer(reason: FetchReason.fileNotWritten) }
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
    }
}

final class Transfer: NSObject, URLSessionDataDelegate {
    private let limit: Int
    private let receive: (Data) throws -> Void
    private let ended = DispatchSemaphore(value: 0)
    private var received = 0
    private var firstFailure: FetchFailure?

    init(limit: Int, receive: @escaping (Data) throws -> Void) {
        self.limit = limit
        self.receive = receive
    }

    func waitUntilItEnds() {
        ended.wait()
    }

    func requireSuccess() throws {
        if let firstFailure { throw firstFailure }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        end(task, because: .noAnswer(reason: FetchReason.sentElsewhere))
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let failure = reasonToRefuse(response) else { return completionHandler(.allow) }
        end(dataTask, because: failure)
        completionHandler(.cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard firstFailure == nil else { return }
        if let failure = reasonToRefuse(data) {
            end(dataTask, because: failure)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            keepFirst(.noAnswer(reason: FetchReason.of(error)))
        }
        ended.signal()
    }

    private func reasonToRefuse(_ response: URLResponse) -> FetchFailure? {
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            return .noAnswer(reason: FetchReason.serverError)
        }
        return response.expectedContentLength > Int64(limit) ? .largerThanAllowed : nil
    }

    private func reasonToRefuse(_ data: Data) -> FetchFailure? {
        received += data.count
        guard received <= limit else { return .largerThanAllowed }
        do {
            try receive(data)
            return nil
        } catch {
            return error as? FetchFailure ?? .noAnswer(reason: FetchReason.fileNotWritten)
        }
    }

    private func end(_ task: URLSessionTask, because failure: FetchFailure) {
        keepFirst(failure)
        task.cancel()
    }

    private func keepFirst(_ failure: FetchFailure) {
        if firstFailure == nil { firstFailure = failure }
    }
}

struct DownloadPace {
    static let slowestBytesPerSecond = 20_480.0
    static let secondsOfPatience: TimeInterval = 120

    private var periodStart: Date
    private var bytesInPeriod = 0

    init(startingAt time: Date) {
        periodStart = time
    }

    mutating func isTooSlow(after bytes: Int, at time: Date) -> Bool {
        bytesInPeriod += bytes
        let seconds = time.timeIntervalSince(periodStart)
        guard seconds >= DownloadPace.secondsOfPatience else { return false }
        let isTooSlow = Double(bytesInPeriod) < seconds * DownloadPace.slowestBytesPerSecond
        periodStart = time
        bytesInPeriod = 0
        return isTooSlow
    }
}

enum FetchReason {
    static let hostNotFound = "the host name could not be found"
    static let noConnection = "no connection could be made"
    static let serverError = "the server answered with an error"
    static let fileNotWritten = "the file could not be written"
    static let tookTooLong = "it took too long"
    static let notTrusted = "the secure connection could not be trusted"
    static let sentElsewhere = "the server tried to send us somewhere else"
    static let notHTTPS = "the address is not an HTTPS address"

    static func of(_ error: Error) -> String {
        switch URLError.Code(rawValue: (error as NSError).code) {
        case .cannotFindHost, .dnsLookupFailed:
            return hostNotFound
        case .cannotConnectToHost, .notConnectedToInternet, .networkConnectionLost:
            return noConnection
        case .timedOut:
            return tookTooLong
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected,
             .clientCertificateRequired, .appTransportSecurityRequiresSecureConnection:
            return notTrusted
        default:
            return "network error \((error as NSError).code)"
        }
    }
}
