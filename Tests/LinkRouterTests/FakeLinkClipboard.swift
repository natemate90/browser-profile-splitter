@testable import LinkRouter

final class FakeLinkClipboard: LinkClipboard {
    var refuses = false
    private(set) var texts: [String] = []

    func write(_ text: String) -> Bool {
        if refuses { return false }
        texts.append(text)
        return true
    }
}
