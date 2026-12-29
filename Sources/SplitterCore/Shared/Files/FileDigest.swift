import CryptoKit
import Foundation

enum FileDigest {
    static func sha256(of file: URL) throws -> String {
        sha256(of: try Data(contentsOf: file, options: .mappedIfSafe))
    }

    static func sha256(of bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}
