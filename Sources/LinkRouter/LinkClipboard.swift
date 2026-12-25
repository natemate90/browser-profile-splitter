import AppKit

protocol LinkClipboard {
    func write(_ text: String) -> Bool
}

struct MacLinkClipboard: LinkClipboard {
    func write(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}
