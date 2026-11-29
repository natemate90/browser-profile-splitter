import CoreGraphics
import CoreText
import Foundation

struct MeasuredLine {
    static let heavyWeight = 0.56

    let line: CTLine
    let width: Double
    let height: Double
    let descent: Double

    init(_ text: String, fontSize: Double) {
        let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let style = [kCTFontAttributeName: MeasuredLine.heavySystemFont(ofSize: fontSize),
                     kCTForegroundColorAttributeName: white] as CFDictionary
        line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, style))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
        height = (ascent + descent + leading).rounded(.up)
        self.descent = descent
    }

    private static func heavySystemFont(ofSize size: Double) -> CTFont {
        let regular = CTFontCreateUIFontForLanguage(.system, size, nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let heavy = [kCTFontTraitsAttribute: [kCTFontWeightTrait: heavyWeight] as CFDictionary] as CFDictionary
        let description = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(regular), heavy)
        return CTFontCreateWithFontDescriptor(description, size, nil)
    }
}
