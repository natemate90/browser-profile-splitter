import Foundation

struct LogFile {
    let file: URL
    let largestSize: Int?

    init(_ file: URL, startingAfreshAbove largestSize: Int? = nil) {
        self.file = file
        self.largestSize = largestSize
    }

    var earlierFile: URL { file.appendingPathExtension("1") }

    func record(_ message: String, at time: Date = Date()) {
        do {
            try write(message, at: time)
        } catch {
            StandardError.write("Could not write to \(file.path): \(message)")
        }
    }

    func write(_ message: String, at time: Date) throws {
        keepEarlierLinesAsideWhenTooLarge()
        try append("\(Timestamp.readable(time)) \(message)\n")
    }

    private func keepEarlierLinesAsideWhenTooLarge() {
        guard let largestSize, let size = Files.size(of: file), size > largestSize else { return }
        rename(file.path, earlierFile.path)
    }

    private func append(_ line: String) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(file.path, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try handle.write(contentsOf: Data(line.utf8))
    }
}

enum StandardError {
    static func write(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
