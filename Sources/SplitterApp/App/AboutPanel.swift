import AppKit
import SplitterCore

enum AboutPanel {
    static let credits = "Unofficial. Not affiliated with Brave Software, Inc., Google LLC or Apple Inc. No warranty."

    @MainActor
    static func show() {
        NSApplication.shared.orderFrontStandardAboutPanel(options: [
            .applicationVersion: ProductVersion.text,
            .version: "",
            .credits: NSAttributedString(string: credits, attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.labelColor,
            ]),
        ])
    }
}
