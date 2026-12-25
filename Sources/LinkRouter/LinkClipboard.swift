import AppKit

protocol LinkClipboard {
    func write(_ text: String)
}

struct MacLinkClipboard: LinkClipboard {
    func write(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
