#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import SplitterCore

enum TestPicture {
    static let orange = CGColor(srgbRed: 0.984, green: 0.329, blue: 0.169, alpha: 1)
    static let blue = CGColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 1)
    static let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

    static func image(width: Int, height: Int, colour: CGColor = blue, margin: Int = 0) throws -> CGImage {
        let canvas = try PixelCanvas(width: width, height: height)
        canvas.context.setFillColor(colour)
        canvas.context.fill(canvas.whole.insetBy(dx: CGFloat(margin), dy: CGFloat(margin)))
        return try canvas.picture()
    }

    static func png(width: Int, height: Int, colour: CGColor = blue) throws -> Data {
        try encoded(image(width: width, height: height, colour: colour), as: .png)
    }

    static func svg(width: Int, height: Int) -> Data {
        Data("""
            <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)">
            <rect width="\(width)" height="\(height)" fill="#3366cc"/></svg>
            """.utf8)
    }

    static func bmp(width: Int, height: Int) throws -> Data {
        try encoded(image(width: width, height: height), as: .bmp)
    }

    static func braveIcon() throws -> Data {
        try encoded(image(width: 256, height: 256, colour: orange, margin: 32), as: .png)
    }

    static func encoded(_ image: CGImage, as type: UTType) throws -> Data {
        let bytes = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil) else {
            throw Problem("the test picture cannot be made.")
        }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else {
            throw Problem("the test picture cannot be written.")
        }
        return bytes as Data
    }
}
#endif
