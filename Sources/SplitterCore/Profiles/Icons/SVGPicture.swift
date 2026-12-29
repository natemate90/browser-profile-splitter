import AppKit

enum SVGPicture {
    static let longestSide = 1024
    private static let opening = Data("<svg".utf8)

    static func drawn(from bytes: Data) -> PNGPicture? {
        guard bytes.range(of: opening) != nil,
              let drawing = NSImage(data: bytes)?.representations.first, !(drawing is NSBitmapImageRep),
              let canvas = canvas(fitting: drawing.size) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas.context, flipped: false)
        guard drawing.draw(in: canvas.whole) else { return nil }
        return (try? canvas.picture()).map { PNGPicture($0) }
    }

    private static func canvas(fitting size: CGSize) -> PixelCanvas? {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        let scale = CGFloat(longestSide) / max(size.width, size.height)
        return try? PixelCanvas(width: pixels(size.width * scale), height: pixels(size.height * scale))
    }

    private static func pixels(_ length: CGFloat) -> Int {
        max(1, Int(length.rounded()))
    }
}
