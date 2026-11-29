import Foundation

struct StraightColour {
    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(withoutOpacityOf pixel: Pixel) {
        let opacity = pixel.opacity
        red = Double(pixel.red) / 255 / opacity
        green = Double(pixel.green) / 255 / opacity
        blue = Double(pixel.blue) / 255 / opacity
    }

    init(_ colour: HueSaturationValue) {
        let parts = colour.redGreenBlue
        self.init(red: parts.red, green: parts.green, blue: parts.blue)
    }

    var hueSaturationValue: HueSaturationValue {
        HueSaturationValue(red: min(red, 1), green: min(green, 1), blue: min(blue, 1))
    }

    func moved(towards goal: StraightColour, by weight: Double) -> StraightColour {
        StraightColour(red: red + (goal.red - red) * weight, green: green + (goal.green - green) * weight,
                       blue: blue + (goal.blue - blue) * weight)
    }

    func pixel(withAlpha alpha: UInt8) -> Pixel {
        let opacity = Double(alpha) / 255
        return Pixel(red: StraightColour.byte(red * opacity), green: StraightColour.byte(green * opacity),
                     blue: StraightColour.byte(blue * opacity), alpha: alpha)
    }

    private static func byte(_ share: Double) -> UInt8 {
        UInt8(min(max((share * 255).rounded(), 0), 255))
    }
}
