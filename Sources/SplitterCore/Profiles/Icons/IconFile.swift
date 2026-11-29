import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum IconFile {
    static let pointSizes = [16, 32, 128, 256, 512]
    static let scales = [1, 2]
    static let dotsPerInch = 72

    static func bytes(showing picture: CGImage) throws -> Data {
        let sizes = pointSizes.flatMap { points in scales.map { (points: points, scale: $0) } }
        let bytes = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(bytes, UTType.icns.identifier as CFString, sizes.count, nil) else {
            throw Problem("cannot build the icon file.")
        }
        for size in sizes {
            let density = dotsPerInch * size.scale
            let facts = [kCGImagePropertyDPIWidth: density, kCGImagePropertyDPIHeight: density] as CFDictionary
            CGImageDestinationAddImage(file, try scaled(picture, toSide: size.points * size.scale), facts)
        }
        guard CGImageDestinationFinalize(file) else {
            throw Problem("cannot build the icon file.")
        }
        return bytes as Data
    }

    static func largestPicture(in file: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        let pictures = (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
        return pictures.max { $0.width < $1.width }
    }

    static func scaled(_ picture: CGImage, toSide side: Int) throws -> CGImage {
        let canvas = try PixelCanvas(side: side)
        canvas.draw(picture)
        return try canvas.picture()
    }
}
