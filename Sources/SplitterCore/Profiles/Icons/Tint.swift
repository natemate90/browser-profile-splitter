import Foundation

struct Tint {
    static let braveOrange = HueSaturationValue(red: 0.984, green: 0.329, blue: 0.169)
    static let saturationLeftUntouched = 0.05
    static let saturationFullyTinted = 0.25

    private let target: HueSaturationValue

    init(_ colour: IconColour) {
        target = HueSaturationValue(red: colour.red, green: colour.green, blue: colour.blue)
    }

    func tinted(_ pixel: Pixel) -> Pixel {
        guard pixel.alpha > 0 else { return pixel }
        let colour = StraightColour(withoutOpacityOf: pixel)
        let original = colour.hueSaturationValue
        let share = shareOfTint(forSaturation: original.saturation)
        guard share > 0 else { return pixel }
        return colour.moved(towards: StraightColour(recoloured(original)), by: share).pixel(withAlpha: pixel.alpha)
    }

    private func shareOfTint(forSaturation saturation: Double) -> Double {
        let range = Tint.saturationFullyTinted - Tint.saturationLeftUntouched
        return min(max((saturation - Tint.saturationLeftUntouched) / range, 0), 1)
    }

    private func recoloured(_ colour: HueSaturationValue) -> HueSaturationValue {
        HueSaturationValue(hue: target.hue,
                           saturation: min(colour.saturation * target.saturation / Tint.braveOrange.saturation, 1),
                           value: min(colour.value * target.value / Tint.braveOrange.value, 1))
    }
}
