import AppKit

let path = CommandLine.arguments[1]
let forPhone = CommandLine.arguments.dropFirst(2).contains("--ios")
let formats: [(String, Int)] = [
    ("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
    ("ic08", 256), ("ic09", 512), ("ic10", 1024)
]

func render(size: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                       colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    let violet = NSColor(srgbRed: 0.22, green: 0.15, blue: 0.25, alpha: 1)
    let charcoal = NSColor(srgbRed: 0.08, green: 0.06, blue: 0.11, alpha: 1)
    let gradient = NSGradient(starting: charcoal, ending: violet)
    if forPhone {
        gradient?.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), angle: 65)
    } else {
        let tile = NSBezierPath(roundedRect: NSRect(x: 84, y: 84, width: 856, height: 856), xRadius: 194, yRadius: 194)
        gradient?.draw(in: tile, angle: 65)
        NSColor.white.withAlphaComponent(0.16).setStroke()
        tile.lineWidth = 4
        tile.stroke()
    }

    let peach = NSColor(srgbRed: 1, green: 0.70, blue: 0.52, alpha: 1)
    let track = NSBezierPath(ovalIn: NSRect(x: 252, y: 252, width: 520, height: 520))
    peach.withAlphaComponent(0.20).setStroke()
    track.lineWidth = 31
    track.stroke()

    peach.setStroke()
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 260, startAngle: 90, endAngle: -158, clockwise: true)
    arc.lineWidth = 32
    arc.lineCapStyle = .round
    arc.stroke()

    let hands = NSBezierPath()
    hands.move(to: NSPoint(x: 512, y: 633))
    hands.line(to: NSPoint(x: 512, y: 512))
    hands.line(to: NSPoint(x: 585, y: 465))
    hands.lineWidth = 28
    hands.lineJoinStyle = .round
    hands.lineCapStyle = .round
    hands.stroke()

    NSGraphicsContext.restoreGraphicsState()
    if forPhone {
        guard let image = bitmap.cgImage,
              let opaque = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        opaque.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        guard let icon = opaque.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])
    }
    return bitmap.representation(using: .png, properties: [:])
}

func chunk(_ type: String, contents: Data) -> Data {
    var result = Data(type.utf8)
    var length = UInt32(contents.count + 8).bigEndian
    withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
    result.append(contents)
    return result
}

let output = URL(fileURLWithPath: path)
if forPhone {
    guard let png = render(size: 1024) else { fatalError("Could not render icon") }
    try png.write(to: output)
} else {
    var images = Data()
    for (format, size) in formats {
        guard let png = render(size: size) else { fatalError("Could not render icon") }
        images.append(chunk(format, contents: png))
    }
    try chunk("icns", contents: images).write(to: output)
}
