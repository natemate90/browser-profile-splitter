import Foundation

struct ToolResult {
    let exitStatus: Int32
    let output: String
}

protocol ToolRunner {
    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult
}

struct ProcessToolRunner: ToolRunner {
    var secondsToWait: TimeInterval?

    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult {
        let process = Process()
        let output = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let bytes = try everythingWritten(to: output, by: process)
        process.waitUntilExit()
        return ToolResult(exitStatus: process.terminationStatus, output: String(decoding: bytes, as: UTF8.self))
    }

    private func everythingWritten(to output: Pipe, by process: Process) throws -> Data {
        guard let secondsToWait else { return output.fileHandleForReading.readDataToEndOfFile() }
        let read = Reading()
        let finished = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            read.bytes = output.fileHandleForReading.readDataToEndOfFile()
            finished.signal()
        }
        guard finished.wait(timeout: .now() + secondsToWait) == .success else {
            process.terminate()
            throw Problem("\(process.executableURL?.lastPathComponent ?? "the tool") gave no answer in \(secondsToWait) seconds.")
        }
        return read.bytes
    }

    private final class Reading {
        var bytes = Data()
    }
}
