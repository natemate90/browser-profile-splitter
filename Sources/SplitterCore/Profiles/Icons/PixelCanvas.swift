import CoreGraphics
import Foundation

final class PixelCanvas {
    static let bytesPerPixel = 4

    let width: Int
    let height: Int
    let context: CGContext
    private let pixels: UnsafeMutablePointer<UInt8>

    init(width: Int, height: Int) throws {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * PixelCanvas.bytesPerPixel, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let memory = context.data else {
            throw Problem("cannot draw the icon.")
        }
        self.width = width
        self.height = height
        self.context = context
        pixels = memory.bindMemory(to: UInt8.self, capacity: width * height * PixelCanvas.bytesPerPixel)
        context.interpolationQuality = .high
    }

    convenience init(side: Int) throws {
        try self.init(width: side, height: side)
    }

    var whole: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

    func draw(_ picture: CGImage) {
        context.draw(picture, in: whole)
    }

    func picture() throws -> CGImage {
        guard let picture = context.makeImage() else {
            throw Problem("cannot build the new icon.")
        }
        return picture
    }

    func pixel(column: Int, row: Int) -> Pixel {
        let start = (row * width + column) * PixelCanvas.bytesPerPixel
        return Pixel(red: pixels[start], green: pixels[start + 1], blue: pixels[start + 2], alpha: pixels[start + 3])
    }

    func set(_ pixel: Pixel, column: Int, row: Int) {
        let start = (row * width + column) * PixelCanvas.bytesPerPixel
        pixels[start] = pixel.red
        pixels[start + 1] = pixel.green
        pixels[start + 2] = pixel.blue
        pixels[start + 3] = pixel.alpha
    }

    func bounds(ofPixelsWhere matches: (Pixel) -> Bool) -> PixelBounds {
        var bounds = PixelBounds()
        for row in 0..<height {
            for column in 0..<width where matches(pixel(column: column, row: row)) {
                bounds.include(column: column, row: row)
            }
        }
        return bounds
    }

    func rectangle(of bounds: PixelBounds) -> CGRect {
        CGRect(x: bounds.left, y: height - 1 - bounds.bottom, width: bounds.width, height: bounds.height)
    }
}
