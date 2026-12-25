@testable import LinkRouter

final class FakeLinkClipboard: LinkClipboard {
    private(set) var texts: [String] = []

    func write(_ text: String) {
        texts.append(text)
    }
}
