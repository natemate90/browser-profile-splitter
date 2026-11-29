import CryptoKit
import Foundation

enum FileDigest {
    static func sha256(of file: URL) throws -> String {
        let bytes = try Data(contentsOf: file, options: .mappedIfSafe)
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}
