import CoreGraphics
import CoreText
import Foundation

enum IconPainter {
    static let side = 1024

    static func picture(from braveIcon: CGImage, colour: IconColour, label: IconLabel, logo: CGImage?) throws -> CGImage {
        let canvas = try PixelCanvas(side: side)
        canvas.draw(braveIcon)
        let solid = recolour(canvas, with: Tint(colour))
        if solid.isWiderAndTallerThanOnePixel {
            let shape = canvas.rectangle(of: solid)
            if let logo {
                drawTile(showing: logo, on: shape, in: canvas.context)
            } else {
                drawBand(saying: label.text, on: shape, in: canvas.context)
            }
        }
        return try canvas.picture()
    }

    static func trimmed(_ logo: CGImage) throws -> CGImage {
        let canvas = try PixelCanvas(width: logo.width, height: logo.height)
        canvas.draw(logo)
        let ink = canvas.bounds { $0.isInk }
        guard !ink.isEmpty else {
            throw Problem("the logo picture is empty.")
        }
        let frame = CGRect(x: ink.left, y: ink.top, width: ink.width, height: ink.height)
        guard let trimmed = try canvas.picture().cropping(to: frame) else {
            throw Problem("the logo picture cannot be trimmed.")
        }
        return trimmed
    }

    private static func recolour(_ canvas: PixelCanvas, with tint: Tint) -> PixelBounds {
        var solid = PixelBounds()
        for row in 0..<canvas.height {
            for column in 0..<canvas.width {
                let pixel = canvas.pixel(column: column, row: row)
                if pixel.alpha == 0 { continue }
                if pixel.isMostlySolid { solid.include(column: column, row: row) }
                canvas.set(tint.tinted(pixel), column: column, row: row)
            }
        }
        return solid
    }

    private static func drawBand(saying label: String, on shape: CGRect, in context: CGContext) {
        let band = CGRect(x: shape.minX, y: shape.minY, width: shape.width, height: shape.height * 0.32)
        context.saveGState()
        context.setBlendMode(.sourceAtop)
        context.setFillColor(CGColor(srgbRed: 0.06, green: 0.08, blue: 0.11, alpha: 0.9))
        context.fill(band)
        context.restoreGState()
        let line = largestLine(saying: label, fitting: band)
        let lowerLeft = CGPoint(x: band.midX - line.width / 2, y: band.midY - line.height / 2 + band.height * 0.04)
        context.textPosition = CGPoint(x: lowerLeft.x, y: lowerLeft.y + line.descent)
        CTLineDraw(line.line, context)
    }

    private static func largestLine(saying label: String, fitting band: CGRect) -> MeasuredLine {
        var fontSize = band.height * 0.62
        while true {
            let line = MeasuredLine(label, fontSize: fontSize)
            fontSize -= 4
            if line.width <= band.width * 0.84 || fontSize <= 20 { return line }
        }
    }

    private static func drawTile(showing logo: CGImage, on shape: CGRect, in context: CGContext) {
        let side = shape.width * 0.44
        let gap = shape.width * 0.04
        let tile = CGRect(x: shape.maxX - gap - side, y: shape.minY + gap, width: side, height: side)
        let outline = CGPath(roundedRect: tile, cornerWidth: side * 0.24, cornerHeight: side * 0.24, transform: nil)
        fillWithShadow(outline, tileSide: side, in: context)
        strokeThinly(outline, tileSide: side, in: context)
        let room = tile.insetBy(dx: side * 0.1, dy: side * 0.1)
        let scale = min(room.width / CGFloat(logo.width), room.height / CGFloat(logo.height))
        let drawn = CGSize(width: CGFloat(logo.width) * scale, height: CGFloat(logo.height) * scale)
        context.draw(logo, in: CGRect(x: room.midX - drawn.width / 2, y: room.midY - drawn.height / 2,
                                      width: drawn.width, height: drawn.height))
    }

    private static func fillWithShadow(_ outline: CGPath, tileSide side: CGFloat, in context: CGContext) {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -side * 0.03), blur: side * 0.1,
                          color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.45))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.addPath(outline)
        context.fillPath()
        context.restoreGState()
    }

    private static func strokeThinly(_ outline: CGPath, tileSide side: CGFloat, in context: CGContext) {
        context.saveGState()
        context.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.14))
        context.setLineWidth(side * 0.012)
        context.addPath(outline)
        context.strokePath()
        context.restoreGState()
    }
}
