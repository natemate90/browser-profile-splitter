import AppKit

final class SwitcherView: NSView {
    private let items: [SwitcherItem]
    private let defaultName: String
    private let tileWidth: CGFloat
    private let iconSide: CGFloat
    private let edge: CGFloat = 14
    private let gap: CGFloat = 4
    private let tileHeight: CGFloat = 134
    var onClick: ((Int) -> Void)?
    var onCoffee: (() -> Void)?
    var isPaused = false {
        didSet { if isPaused != oldValue { needsDisplay = true } }
    }
    var fraction: CGFloat = 1 {
        didSet { setNeedsDisplay(barTrack.insetBy(dx: -2, dy: -2)) }
    }

    init(items: [SwitcherItem], defaultName: String, maxWidth: CGFloat) {
        self.items = items
        self.defaultName = defaultName
        let count = CGFloat(max(items.count, 1))
        let room = (maxWidth - 2 * edge - (count - 1) * gap) / count
        tileWidth = max(64, min(108, room.rounded(.down)))
        iconSide = min(60, tileWidth - 28)
        let width = 2 * edge + count * tileWidth + (count - 1) * gap
        let height = edge + tileHeight + 10 + 16 + 6 + 14 + 10 + 4 + edge
        super.init(frame: NSRect(x: 0, y: 0, width: max(width, 300), height: height))
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var rowStart: CGFloat {
        let count = CGFloat(max(items.count, 1))
        return ((bounds.width - count * tileWidth - (count - 1) * gap) / 2).rounded()
    }

    private func tileRect(_ index: Int) -> NSRect {
        NSRect(x: rowStart + CGFloat(index) * (tileWidth + gap), y: edge,
               width: tileWidth, height: tileHeight)
    }

    private var barTrack: NSRect {
        NSRect(x: edge + 4, y: bounds.height - edge - 4, width: bounds.width - 2 * edge - 8, height: 4)
    }

    private var coffeeText: NSAttributedString {
        NSAttributedString(string: "\u{2615} Buy me a coffee", attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.linkColor
        ])
    }

    private var coffeeRect: NSRect {
        let size = coffeeText.size()
        return NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: edge + tileHeight + 10 + 16 + 6,
                      width: size.width.rounded(.up), height: 14)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if coffeeRect.insetBy(dx: -6, dy: -3).contains(point) {
            onCoffee?()
            return
        }
        for index in items.indices where tileRect(index).contains(point) {
            onClick?(index)
            return
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let body = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18)
        NSColor.windowBackgroundColor.setFill()
        body.fill()
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        body.lineWidth = 1
        body.stroke()
        for (index, item) in items.enumerated() { drawTile(item, in: tileRect(index)) }
        drawHint()
        coffeeText.draw(in: coffeeRect)
        drawBar()
    }

    private func drawTile(_ item: SwitcherItem, in tile: NSRect) {
        let accent = NSColor.controlAccentColor
        if item.isDefault {
            let frame = NSBezierPath(roundedRect: tile.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
            accent.withAlphaComponent(0.16).setFill()
            frame.fill()
            accent.setStroke()
            frame.lineWidth = 2
            frame.stroke()
        }
        let iconRect = NSRect(x: tile.midX - iconSide / 2, y: tile.minY + 10,
                              width: iconSide, height: iconSide)
        item.icon?.draw(in: iconRect, from: .zero, operation: .sourceOver,
                        fraction: 1, respectFlipped: true,
                        hints: [.interpolation: NSImageInterpolation.high.rawValue])

        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        centred.lineBreakMode = .byTruncatingTail
        let name = NSAttributedString(string: item.name, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: item.isDefault ? .semibold : .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centred
        ])
        name.draw(in: NSRect(x: tile.minX + 5, y: iconRect.maxY + 6, width: tile.width - 10, height: 16))

        let cap = NSRect(x: tile.midX - 17, y: iconRect.maxY + 28, width: 34, height: 26)
        let capPath = NSBezierPath(roundedRect: cap, xRadius: 7, yRadius: 7)
        if item.isDefault {
            accent.setFill()
            capPath.fill()
        } else {
            NSColor.labelColor.withAlphaComponent(0.10).setFill()
            capPath.fill()
            NSColor.labelColor.withAlphaComponent(0.35).setStroke()
            capPath.lineWidth = 1
            capPath.stroke()
        }
        let digitColor: NSColor = item.isDefault ? .white : .labelColor
        let font = NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .bold)
        let digit = NSAttributedString(string: String(item.number), attributes: [
            .font: font,
            .foregroundColor: digitColor,
            .paragraphStyle: centred
        ])
        let lineHeight = (font.ascender - font.descender).rounded(.up)
        digit.draw(in: NSRect(x: cap.minX, y: cap.midY - lineHeight / 2 - 0.5,
                              width: cap.width, height: lineHeight))
    }

    private func drawHint() {
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        centred.lineBreakMode = .byTruncatingMiddle
        let text = NSAttributedString(
            string: (isPaused ? "Paused  \u{00B7}  " : "") + "Return or Space opens " + defaultName
                + "  \u{00B7}  Esc cancels",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: centred
            ])
        text.draw(in: NSRect(x: edge, y: edge + tileHeight + 10, width: bounds.width - 2 * edge, height: 16))
    }

    private func drawBar() {
        let track = barTrack
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let width = track.width * max(0, min(1, fraction))
        guard width > 0 else { return }
        if isPaused {
            NSColor.secondaryLabelColor.setFill()
        } else {
            NSColor.controlAccentColor.setFill()
        }
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: width, height: track.height),
                     xRadius: 2, yRadius: 2).fill()
    }
}
