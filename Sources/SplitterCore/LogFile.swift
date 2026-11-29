import Foundation

struct LogFile {
    let file: URL

    init(_ file: URL) {
        self.file = file
    }

    func record(_ message: String, at time: Date = Date()) {
        let line = "\(Timestamp.readable(time)) \(message)\n"
        do {
            try append(line)
        } catch {
            StandardError.write("Could not write to \(file.path): \(message)")
        }
    }

    private func append(_ line: String) throws {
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
