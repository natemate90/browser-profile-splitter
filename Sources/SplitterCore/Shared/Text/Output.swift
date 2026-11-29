import Foundation

public enum OperationMessage: Equatable {
    case note(String)
    case warning(String)
    case downloaded(bytes: Int, of: Int)
}

public typealias MessageSink = (OperationMessage) -> Void

struct Output {
    let line: (String) -> Void
    let warning: (String) -> Void
    var downloadProgress: (Int, Int) -> Void = { _, _ in }

    static let silent = Output(line: { _ in }, warning: { _ in })

    init(line: @escaping (String) -> Void, warning: @escaping (String) -> Void,
         downloadProgress: @escaping (Int, Int) -> Void = { _, _ in }) {
        self.line = line
        self.warning = warning
        self.downloadProgress = downloadProgress
    }

    init(sendingTo sink: @escaping MessageSink) {
        self.init(line: { sink(.note($0)) }, warning: { sink(.warning($0)) },
                  downloadProgress: { sink(.downloaded(bytes: $0, of: $1)) })
    }

    func alsoRecordingWarnings(in log: LogFile) -> Output {
        Output(line: line, warning: { [warning] text in
            warning(text)
            log.record(text)
        }, downloadProgress: downloadProgress)
    }
}
