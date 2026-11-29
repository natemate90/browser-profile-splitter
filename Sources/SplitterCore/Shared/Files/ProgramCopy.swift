import Foundation

struct ProgramCopy {
    var write: (_ bytes: Data, _ file: URL, _ permissions: Int) throws -> Void = { bytes, file, permissions in
        try Files.create(file, holding: bytes, permissions: permissions)
    }

    func make(of source: URL, at target: URL, permissions: Int) throws {
        guard Files.isFile(source), let bytes = FileManager.default.contents(atPath: source.path) else {
            throw Problem("the program \(source.lastPathComponent) could not be read at \(source.path).")
        }
        try write(bytes, target, permissions)
        guard try FileDigest.sha256(of: target) == FileDigest.sha256(of: source) else {
            throw Problem("the copy of \(source.path) does not match the original (SHA-256). Nothing was installed.")
        }
    }
}
