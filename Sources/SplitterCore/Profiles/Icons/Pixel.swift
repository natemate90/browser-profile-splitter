import Foundation

struct Pixel: Equatable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
    var alpha: UInt8

    var opacity: Double { Double(alpha) / 255 }
    var isMostlySolid: Bool { opacity > 0.5 }

    var isInk: Bool {
        let paper = 255 - Int(alpha)
        return min(Int(red), Int(green), Int(blue)) + paper < 236
    }
}
