import Foundation

final class UpdaterRunLock {
    let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    static func take(at file: URL) throws -> UpdaterRunLock? {
        let descriptor = open(file.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            return UpdaterRunLock(descriptor: descriptor)
        }
        let reason = errno
        close(descriptor)
        guard reason == EWOULDBLOCK else { throw POSIXError(POSIXErrorCode(rawValue: reason) ?? .EIO) }
        return nil
    }

    func release() {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}
