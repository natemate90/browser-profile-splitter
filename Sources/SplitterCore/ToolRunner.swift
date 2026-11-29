import Foundation

struct ToolResult {
    let exitStatus: Int32
    let output: String
}

protocol ToolRunner {
    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult
}

struct ProcessToolRunner: ToolRunner {
    func run(_ tool: URL, _ arguments: [String]) throws -> ToolResult {
        let process = Process()
        let output = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let bytes = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ToolResult(exitStatus: process.terminationStatus, output: String(decoding: bytes, as: UTF8.self))
    }
}
