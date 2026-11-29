import Foundation

struct PixelBounds {
    private(set) var left = Int.max
    private(set) var right = -1
    private(set) var top = Int.max
    private(set) var bottom = -1

    var isWiderAndTallerThanOnePixel: Bool { right > left && bottom > top }
    var isEmpty: Bool { right < left || bottom < top }
    var width: Int { right - left + 1 }
    var height: Int { bottom - top + 1 }

    mutating func include(column: Int, row: Int) {
        left = min(left, column)
        right = max(right, column)
        top = min(top, row)
        bottom = max(bottom, row)
    }
}
