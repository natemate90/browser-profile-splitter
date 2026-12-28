import AppKit

final class SwitcherView: NSView {
    private let items: [SwitcherItem]
    private let defaultName: String
    private let tileWidth: CGFloat
    private let iconSide: CGFloat
    private let edge: CGFloat = 14
    private let gap: CGFloat = 4
    private let tileHeight: CGFloat = 134
    private let buttonHeight: CGFloat = 28
    private let keycapSize = NSSize(width: 20, height: 18)
    private let copyLabelInset: CGFloat = 30
    private let sites: [String]
    private let siteRowHeight: CGFloat = 24
    private let siteLabelInset: CGFloat = 24
    var onClick: ((Int) -> Void)?
    var onCopy: (() -> Void)?
    var onCoffee: (() -> Void)?
    var onSite: ((Int) -> Void)?
    var tickedSite: Int? {
        didSet { needsDisplay = true }
    }
    var ruleWasRefused = false {
        didSet { needsDisplay = true }
    }
    var proof: SwitcherProof? {
        didSet { needsDisplay = true }
    }
    var isStopped = false {
        didSet { if isStopped != oldValue { needsDisplay = true } }
    }
    var fraction: CGFloat = 1 {
        didSet { setNeedsDisplay(barTrack.insetBy(dx: -2, dy: -2)) }
    }

    init(items: [SwitcherItem], defaultName: String, sites: [String], maxWidth: CGFloat) {
        self.sites = sites
        self.items = items
        self.defaultName = defaultName
        let count = CGFloat(max(items.count, 1))
        let room = (maxWidth - 2 * edge - (count - 1) * gap) / count
        tileWidth = max(64, min(108, room.rounded(.down)))
        iconSide = min(60, tileWidth - 28)
        let width = 2 * edge + count * tileWidth + (count - 1) * gap
        let siteRows = CGFloat(sites.count) * siteRowHeight + (sites.isEmpty ? 0 : 8)
        let height = edge + tileHeight + 10 + 16 + 8 + siteRows + buttonHeight + 10 + 4 + edge
        let widestHint = SwitcherView.hint(opening: defaultName, isStopped: true)
            .size(withAttributes: [.font: SwitcherView.hintFont]).width.rounded(.up)
        let widestSite = sites.map { SwitcherView.siteLabel($0).size().width.rounded(.up) + siteLabelInset }.max() ?? 0
        let widthForText = min(max(widestHint, widestSite) + 2 * edge, maxWidth)
        super.init(frame: NSRect(x: 0, y: 0, width: max(width, widthForText), height: height))
    }

    private static let hintFont = NSFont.systemFont(ofSize: 11)

    private static func hint(opening name: String, isStopped: Bool) -> NSString {
        let pause = isStopped ? "Timer off  \u{00B7}  " : ""
        return "\(pause)Return or Space opens \(name)  \u{00B7}  C copies  \u{00B7}  Esc cancels" as NSString
    }

    private static func siteLabel(_ site: String) -> NSAttributedString {
        let cut = NSMutableParagraphStyle()
        cut.lineBreakMode = .byTruncatingMiddle
        return NSAttributedString(string: "Always open \(site) in the profile I pick", attributes: [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: cut
        ])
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

    private var copyLabel: NSAttributedString {
        NSAttributedString(string: "Copy Link", attributes: [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.labelColor
        ])
    }

    private var sitesTop: CGFloat { edge + tileHeight + 10 + 16 + 8 }

    private func siteRect(_ index: Int) -> NSRect {
        let widest = sites.map { SwitcherView.siteLabel($0).size().width.rounded(.up) + siteLabelInset }.max() ?? 0
        let width = min(widest, bounds.width - 2 * edge)
        return NSRect(x: ((bounds.width - width) / 2).rounded(), y: sitesTop + CGFloat(index) * siteRowHeight,
                      width: width, height: siteRowHeight)
    }

    private var copyRect: NSRect {
        let width = copyLabelInset + copyLabel.size().width.rounded(.up) + 8 + 2 * keycapSize.width + 3 + 8
        let row = width + 14 + coffeeText.size().width.rounded(.up)
        return NSRect(x: ((bounds.width - row) / 2).rounded(), y: bounds.height - edge - 4 - 10 - buttonHeight,
                      width: width, height: buttonHeight)
    }

    private var coffeeRect: NSRect {
        let button = copyRect
        return NSRect(x: button.maxX + 14, y: button.midY - 7,
                      width: coffeeText.size().width.rounded(.up), height: 14)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if copyRect.contains(point) {
            onCopy?()
            return
        }
        if coffeeRect.insetBy(dx: -6, dy: -3).contains(point) {
            onCoffee?()
            return
        }
        for index in sites.indices where siteRect(index).contains(point) {
            onSite?(index)
            return
        }
        for index in items.indices where tileRect(index).contains(point) {
            onClick?(index)
            return
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        drawBody()
        guard let proof else { return drawChoices() }
        faded(to: 1 - proof.fade, drawChoices)
        drawProof(proof)
    }

    private func drawBody() {
        let body = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18)
        NSColor.windowBackgroundColor.setFill()
        body.fill()
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        body.lineWidth = 1
        body.stroke()
    }

    private func drawChoices() {
        for (index, item) in items.enumerated() {
            faded(to: tickedSite == nil || item.canHaveARule ? 1 : 0.3) { drawTile(item, in: tileRect(index)) }
        }
        drawHint()
        for index in sites.indices { drawSite(index) }
        drawCopyButton()
        coffeeText.draw(in: coffeeRect)
        drawBar()
    }

    private func faded(to alpha: Double, _ draw: () -> Void) {
        guard alpha > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.setAlpha(alpha)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        draw()
        context.endTransparencyLayer()
        context.restoreGState()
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
            string: ruleWasRefused ? "The rule was not saved. Look under Links in the app."
                : SwitcherView.hint(opening: defaultName, isStopped: isStopped) as String,
            attributes: [
                .font: SwitcherView.hintFont,
                .foregroundColor: ruleWasRefused ? NSColor.systemRed : .secondaryLabelColor,
                .paragraphStyle: centred
            ])
        text.draw(in: NSRect(x: edge, y: edge + tileHeight + 10, width: bounds.width - 2 * edge, height: 16))
    }

    private func drawSite(_ index: Int) {
        let row = siteRect(index)
        let isTicked = tickedSite == index
        let square = NSRect(x: row.minX + 0.5, y: row.midY - 7.5, width: 15, height: 15)
        let box = NSBezierPath(roundedRect: square, xRadius: 4, yRadius: 4)
        (isTicked ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.10)).setFill()
        box.fill()
        if isTicked {
            drawCheck(in: square)
        } else {
            NSColor.labelColor.withAlphaComponent(0.35).setStroke()
            box.stroke()
        }
        let label = SwitcherView.siteLabel(sites[index])
        let height = label.size().height
        label.draw(in: NSRect(x: row.minX + siteLabelInset, y: (row.midY - height / 2).rounded(),
                              width: row.width - siteLabelInset, height: height))
    }

    private func drawCheck(in square: NSRect) {
        let check = NSBezierPath()
        check.move(to: NSPoint(x: square.minX + 3.5, y: square.minY + 8))
        check.line(to: NSPoint(x: square.minX + 6.5, y: square.minY + 11))
        check.line(to: NSPoint(x: square.minX + 11.5, y: square.minY + 4.5))
        check.lineWidth = 2
        check.lineCapStyle = .round
        check.lineJoinStyle = .round
        NSColor.white.setStroke()
        check.stroke()
    }

    private func drawCopyButton() {
        let button = copyRect
        let pill = NSBezierPath(roundedRect: button.insetBy(dx: 0.5, dy: 0.5),
                                xRadius: button.height / 2, yRadius: button.height / 2)
        NSColor.labelColor.withAlphaComponent(0.10).setFill()
        pill.fill()
        NSColor.labelColor.withAlphaComponent(0.35).setStroke()
        pill.lineWidth = 1
        pill.stroke()
        drawCopySign(at: NSPoint(x: button.minX + 12, y: button.midY - 6))
        draw(copyLabel, centredOn: button.midY, from: button.minX + copyLabelInset)
        let letter = NSPoint(x: button.maxX - 8 - keycapSize.width, y: button.midY - keycapSize.height / 2)
        drawKeycap("\u{2318}", at: NSPoint(x: letter.x - 3 - keycapSize.width, y: letter.y))
        drawKeycap("C", at: letter)
    }

    private func drawCopySign(at origin: NSPoint) {
        let sign = NSBezierPath(rect: NSRect(x: origin.x + 4, y: origin.y + 4, width: 6.5, height: 6.5))
        let back: [(CGFloat, CGFloat)] = [(2, 8), (1.5, 8), (1.5, 1.5), (8, 1.5), (8, 2)]
        sign.move(to: NSPoint(x: origin.x + back[0].0, y: origin.y + back[0].1))
        for (x, y) in back.dropFirst() { sign.line(to: NSPoint(x: origin.x + x, y: origin.y + y)) }
        sign.lineWidth = 1.3
        sign.lineJoinStyle = .round
        NSColor.labelColor.setStroke()
        sign.stroke()
    }

    private func drawKeycap(_ key: String, at origin: NSPoint) {
        let cap = NSRect(origin: origin, size: keycapSize)
        let path = NSBezierPath(roundedRect: cap.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        NSColor.white.withAlphaComponent(0.15).setFill()
        path.fill()
        NSColor.labelColor.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 1
        path.stroke()
        let text = NSAttributedString(string: key, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .bold),
            .foregroundColor: NSColor.labelColor
        ])
        draw(text, centredOn: cap.midY, from: (cap.midX - text.size().width / 2).rounded())
    }

    private func draw(_ text: NSAttributedString, centredOn middle: CGFloat, from left: CGFloat) {
        text.draw(at: NSPoint(x: left, y: (middle - text.size().height / 2).rounded()))
    }

    private func drawProof(_ proof: SwitcherProof) {
        let said = NSAttributedString(string: "Link copied", attributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: NSColor.labelColor.withAlphaComponent(proof.textShown)
        ])
        let size = said.size()
        let top = ((bounds.height - 56 - 12 - size.height) / 2).rounded()
        let circle = NSRect(x: (bounds.midX - 28).rounded(), y: top, width: 56, height: 56)
        let ring = NSBezierPath(ovalIn: circle.insetBy(dx: 3, dy: 3))
        NSColor.systemGreen.withAlphaComponent(0.35 * proof.fade).setStroke()
        ring.lineWidth = 3
        ring.stroke()
        drawTick(in: circle, drawn: proof.tickDrawn)
        said.draw(at: NSPoint(x: (bounds.midX - size.width / 2).rounded(), y: circle.maxY + 12))
    }

    private func drawTick(in circle: NSRect, drawn: Double) {
        guard drawn > 0 else { return }
        let start = NSPoint(x: circle.minX + 17, y: circle.minY + 29)
        let corner = NSPoint(x: circle.minX + 25, y: circle.minY + 37)
        let end = NSPoint(x: circle.minX + 40, y: circle.minY + 20)
        let length = hypot(corner.x - start.x, corner.y - start.y) + hypot(end.x - corner.x, end.y - corner.y)
        let tick = NSBezierPath()
        tick.move(to: start)
        tick.line(to: corner)
        tick.line(to: end)
        tick.lineWidth = 4.5
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        tick.setLineDash([length * drawn, length], count: 2, phase: 0)
        NSColor.systemGreen.setStroke()
        tick.stroke()
    }

    private func drawBar() {
        let track = barTrack
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let width = track.width * max(0, min(1, fraction))
        guard width > 0 else { return }
        if isStopped {
            NSColor.secondaryLabelColor.setFill()
        } else {
            NSColor.controlAccentColor.setFill()
        }
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: width, height: track.height),
                     xRadius: 2, yRadius: 2).fill()
    }
}
