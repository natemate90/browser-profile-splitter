import Foundation

public final class UpdateCommand {
    private let stop = StopRequest()
    private let update: MasterUpdate

    public init(checkOnly: Bool, showLine: @escaping (String) -> Void, showWarning: @escaping (String) -> Void,
                showDownloadProgress: @escaping (Int, Int) -> Void) {
        let output = UpdaterOutput(line: showLine, warning: showWarning, downloadProgress: showDownloadProgress)
        update = MasterUpdate.onThisMac(mode: checkOnly ? .checkOnly : .update, locations: .ofCurrentUser,
                                        output: output, stop: stop)
    }

    public func run() -> Int32 {
        update.run()
    }

    public func requestStop(bySignal signal: Int32) {
        stop.request(bySignal: signal)
    }
}
