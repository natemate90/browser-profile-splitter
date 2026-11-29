import Foundation

struct HueSaturationValue {
    let hue: Double
    let saturation: Double
    let value: Double

    init(hue: Double, saturation: Double, value: Double) {
        self.hue = hue
        self.saturation = saturation
        self.value = value
    }

    init(red: Double, green: Double, blue: Double) {
        let high = max(red, green, blue)
        let spread = high - min(red, green, blue)
        hue = HueSaturationValue.hue(red: red, green: green, blue: blue, high: high, spread: spread)
        saturation = high == 0 ? 0 : spread / high
        value = high
    }

    var redGreenBlue: (red: Double, green: Double, blue: Double) {
        let scaled = hue * 6
        let fraction = scaled - scaled.rounded(.down)
        let low = value * (1 - saturation)
        let falling = value * (1 - fraction * saturation)
        let rising = value * (1 - (1 - fraction) * saturation)
        switch Int(scaled) % 6 {
        case 0: return (value, rising, low)
        case 1: return (falling, value, low)
        case 2: return (low, value, rising)
        case 3: return (low, falling, value)
        case 4: return (rising, low, value)
        default: return (value, low, falling)
        }
    }

    private static func hue(red: Double, green: Double, blue: Double, high: Double, spread: Double) -> Double {
        guard spread > 0 else { return 0 }
        let sixth: Double
        if high == red {
            sixth = ((green - blue) / spread).truncatingRemainder(dividingBy: 6)
        } else if high == green {
            sixth = (blue - red) / spread + 2
        } else {
            sixth = (red - green) / spread + 4
        }
        return sixth < 0 ? sixth / 6 + 1 : sixth / 6
    }
}
