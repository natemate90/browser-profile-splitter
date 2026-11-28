import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(("Stopped: " + message + "\n").data(using: .utf8)!)
    exit(1)
}

func parseHex(_ text: String) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
    guard text.range(of: "^#?[0-9A-Fa-f]{6}$", options: .regularExpression) != nil,
          let value = UInt32(text.replacingOccurrences(of: "#", with: ""), radix: 16)
    else { fail("the colour must look like #3366CC.") }
    return (CGFloat((value >> 16) & 255) / 255, CGFloat((value >> 8) & 255) / 255, CGFloat(value & 255) / 255)
}

func rgbToHsv(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> (h: CGFloat, s: CGFloat, v: CGFloat) {
    let high = max(r, g, b)
    let low = min(r, g, b)
    let delta = high - low
    var hue: CGFloat = 0
    if delta > 0 {
        if high == r {
            hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        } else if high == g {
            hue = (b - r) / delta + 2
        } else {
            hue = (r - g) / delta + 4
        }
        hue /= 6
        if hue < 0 { hue += 1 }
    }
    return (hue, high == 0 ? 0 : delta / high, high)
}

func hsvToRgb(_ h: CGFloat, _ s: CGFloat, _ v: CGFloat) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
    let scaled = h * 6
    let sector = Int(scaled) % 6
    let fraction = scaled - floor(scaled)
    let p = v * (1 - s)
    let q = v * (1 - fraction * s)
    let t = v * (1 - (1 - fraction) * s)
    switch sector {
    case 0: return (v, t, p)
    case 1: return (q, v, p)
    case 2: return (p, v, t)
    case 3: return (p, q, v)
    case 4: return (t, p, v)
    default: return (v, p, q)
    }
}

let braveOrange = rgbToHsv(0.984, 0.329, 0.169)

func loadBadge(_ path: String) -> CGImage {
    guard let file = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let picture = CGImageSourceCreateImageAtIndex(file, 0, nil),
          picture.width > 0, picture.height > 0, picture.width <= 4096, picture.height <= 4096,
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8,
                                  bytesPerRow: picture.width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let memory = context.data
    else { fail("cannot read the badge picture \(path).") }

    let width = picture.width, height = picture.height
    context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = memory.bindMemory(to: UInt8.self, capacity: width * height * 4)
    var left = width, right = -1, topRow = height, bottomRow = -1

    for row in 0..<height {
        for column in 0..<width {
            let index = (row * width + column) * 4
            let paper = 255 - Int(pixels[index + 3])
            let darkest = min(Int(pixels[index]), Int(pixels[index + 1]), Int(pixels[index + 2])) + paper
            if darkest >= 236 { continue }
            left = min(left, column); right = max(right, column)
            topRow = min(topRow, row); bottomRow = max(bottomRow, row)
        }
    }

    guard right >= left, bottomRow >= topRow,
          let whole = context.makeImage(),
          let trimmed = whole.cropping(to: CGRect(x: left, y: topRow, width: right - left + 1, height: bottomRow - topRow + 1))
    else { fail("the badge picture \(path) is empty.") }
    return trimmed
}

func drawBadge(_ logo: CGImage, on shape: CGRect, context: CGContext) {
    let side = shape.width * 0.44
    let gap = shape.width * 0.04
    let box = CGRect(x: shape.maxX - gap - side, y: shape.minY + gap, width: side, height: side)
    let outline = CGPath(roundedRect: box, cornerWidth: side * 0.24, cornerHeight: side * 0.24, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -side * 0.03), blur: side * 0.1,
                      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.45))
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    context.addPath(outline)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.14))
    context.setLineWidth(side * 0.012)
    context.addPath(outline)
    context.strokePath()
    context.restoreGState()

    let room = box.insetBy(dx: side * 0.1, dy: side * 0.1)
    let scale = min(room.width / CGFloat(logo.width), room.height / CGFloat(logo.height))
    let drawn = CGSize(width: CGFloat(logo.width) * scale, height: CGFloat(logo.height) * scale)
    context.draw(logo, in: CGRect(x: room.midX - drawn.width / 2, y: room.midY - drawn.height / 2,
                                  width: drawn.width, height: drawn.height))
}

func makeIcon(source: String, output: String, colour: String, label: String, badge: String? = nil) {
    let logo = badge.map(loadBadge)
    let size = 1024
    guard let image = NSImage(contentsOfFile: source) else { fail("cannot read \(source).") }
    var canvas = CGRect(x: 0, y: 0, width: size, height: size)
    guard let original = image.cgImage(forProposedRect: &canvas, context: nil, hints: nil),
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: size * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let memory = context.data
    else { fail("cannot draw the icon.") }

    context.interpolationQuality = .high
    context.draw(original, in: canvas)

    let target = parseHex(colour)
    let targetHsv = rgbToHsv(target.r, target.g, target.b)
    let saturationScale = targetHsv.s / braveOrange.s
    let brightnessScale = targetHsv.v / braveOrange.v

    let pixels = memory.bindMemory(to: UInt8.self, capacity: size * size * 4)
    var left = size, right = -1, topRow = size, bottomRow = -1

    for row in 0..<size {
        for column in 0..<size {
            let index = (row * size + column) * 4
            let alpha = CGFloat(pixels[index + 3]) / 255
            if alpha == 0 { continue }
            if alpha > 0.5 {
                left = min(left, column); right = max(right, column)
                topRow = min(topRow, row); bottomRow = max(bottomRow, row)
            }
            let r = CGFloat(pixels[index]) / 255 / alpha
            let g = CGFloat(pixels[index + 1]) / 255 / alpha
            let b = CGFloat(pixels[index + 2]) / 255 / alpha
            let hsv = rgbToHsv(min(r, 1), min(g, 1), min(b, 1))
            let weight = min(max((hsv.s - 0.05) / 0.2, 0), 1)
            if weight == 0 { continue }
            let tinted = hsvToRgb(targetHsv.h, min(hsv.s * saturationScale, 1), min(hsv.v * brightnessScale, 1))
            pixels[index] = UInt8(((r + (tinted.r - r) * weight) * alpha * 255).rounded())
            pixels[index + 1] = UInt8(((g + (tinted.g - g) * weight) * alpha * 255).rounded())
            pixels[index + 2] = UInt8(((b + (tinted.b - b) * weight) * alpha * 255).rounded())
        }
    }

    let bitmapRowsToCoreGraphicsY = size - 1 - bottomRow
    let shape = CGRect(x: left, y: bitmapRowsToCoreGraphicsY, width: right - left + 1, height: bottomRow - topRow + 1)

    if let logo = logo {
        if right > left && bottomRow > topRow { drawBadge(logo, on: shape, context: context) }
    } else if !label.isEmpty && right > left && bottomRow > topRow {
        let band = CGRect(x: shape.minX, y: shape.minY, width: shape.width, height: shape.height * 0.32)

        context.saveGState()
        context.setBlendMode(.sourceAtop)
        context.setFillColor(CGColor(srgbRed: 0.06, green: 0.08, blue: 0.11, alpha: 0.9))
        context.fill(band)
        context.restoreGState()

        var fontSize = band.height * 0.62
        var attributes: [NSAttributedString.Key: Any] = [:]
        var textSize = CGSize.zero
        repeat {
            attributes = [.font: NSFont.systemFont(ofSize: fontSize, weight: .heavy),
                          .foregroundColor: NSColor.white]
            textSize = (label as NSString).size(withAttributes: attributes)
            fontSize -= 4
        } while textSize.width > band.width * 0.84 && fontSize > 20

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        (label as NSString).draw(at: CGPoint(x: band.midX - textSize.width / 2,
                                             y: band.midY - textSize.height / 2 + band.height * 0.04),
                                 withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
    }

    guard let result = context.makeImage(),
          let png = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:])
    else { fail("cannot build the new icon.") }
    do {
        try png.write(to: URL(fileURLWithPath: output))
    } catch {
        fail("cannot write \(output).")
    }
}

func applyIcon(picture: String, target: String) {
    guard let image = NSImage(contentsOfFile: picture) else { fail("cannot read \(picture).") }
    if !NSWorkspace.shared.setIcon(image, forFile: target, options: []) {
        fail("macOS refused to set the icon on \(target).")
    }
}

func clearIcon(target: String) {
    if !NSWorkspace.shared.setIcon(nil, forFile: target, options: []) {
        fail("macOS refused to remove the icon from \(target).")
    }
}

let arguments = CommandLine.arguments
switch (arguments.count > 1 ? arguments[1] : "", arguments.count) {
case ("make", 6): makeIcon(source: arguments[2], output: arguments[3], colour: arguments[4], label: arguments[5])
case ("make", 7): makeIcon(source: arguments[2], output: arguments[3], colour: arguments[4], label: arguments[5],
                           badge: arguments[6])
case ("apply", 4): applyIcon(picture: arguments[2], target: arguments[3])
case ("clear", 3): clearIcon(target: arguments[2])
default: fail("usage: make <icon in> <png out> <#colour> <label> [badge png] | apply <png> <app> | clear <app>")
}
