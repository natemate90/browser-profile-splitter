import Foundation
import ImageIO
import UniformTypeIdentifiers

struct PNGPicture {
    static let firstBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    static let longestSide = 4096

    let image: CGImage

    var width: Int { image.width }
    var height: Int { image.height }
    var isSquare: Bool { width == height }

    init?(_ bytes: Data) {
        guard bytes.starts(with: PNGPicture.firstBytes),
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              (1...PNGPicture.longestSide).contains(image.width),
              (1...PNGPicture.longestSide).contains(image.height),
              image.dataProvider?.data != nil else { return nil }
        self.image = image
    }

    init(_ image: CGImage) {
        self.image = image
    }

    var bytes: Data? {
        let bytes = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(file, image, nil)
        return CGImageDestinationFinalize(file) ? bytes as Data : nil
    }
}
