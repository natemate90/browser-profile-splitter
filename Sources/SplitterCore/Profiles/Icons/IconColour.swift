import Foundation

public struct IconColour: Equatable {
    public static let rule = "colour must look like #3366CC."

    public let text: String

    public init?(_ text: String) {
        guard text.wholeMatch(of: #/#[0-9A-Fa-f]{6}/#) != nil else { return nil }
        self.text = text
    }

    public init(red: Double, green: Double, blue: Double) {
        let parts = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        text = "#" + parts.map { String(format: "%02X", $0) }.joined()
    }

    public var red: Double { part(at: 1) }
    public var green: Double { part(at: 3) }
    public var blue: Double { part(at: 5) }

    static func stored(in file: URL) -> IconColour? {
        guard Files.isFileNotLink(file), let bytes = FileManager.default.contents(atPath: file.path) else { return nil }
        return IconColour(String(decoding: bytes.prefix(7), as: UTF8.self))
    }

    func store(in file: URL) throws {
        try Files.replace(file, with: Data((text + "\n").utf8))
    }

    private func part(at offset: Int) -> Double {
        let digits = text.dropFirst(offset).prefix(2)
        return Double(UInt8(digits, radix: 16) ?? 0) / 255
    }
}
