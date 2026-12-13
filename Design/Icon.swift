import AppKit

func color(_ hex: UInt32, _ alpha: Double = 1) -> NSColor {
    NSColor(
        srgbRed: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
        blue: Double(hex & 255) / 255, alpha: alpha)
}
func cap(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
func stroke(_ path: NSBezierPath, _ width: CGFloat, _ value: NSColor) {
    path.lineWidth = width
    value.setStroke()
    path.stroke()
}
func gradient(_ path: NSBezierPath, _ colors: [UInt32], angle: Double = -90) {
    NSGradient(colors: colors.map { color($0) })!.draw(in: path, angle: angle)
}
func float(_ path: NSBezierPath, _ value: NSColor, _ offset: CGFloat, _ radius: CGFloat, _ fill: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = value
    shadow.shadowBlurRadius = radius
    shadow.shadowOffset = CGSize(width: 0, height: -offset)
    shadow.set()
    fill.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
}
func sparkle(x: CGFloat, y: CGFloat, size: CGFloat) {
    let p = NSBezierPath()
    p.move(to: CGPoint(x: -0.065, y: 0.98))
    for i in 0..<4 {
        let a = Double(i) * .pi / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * cos(a) - y * sin(a), y: y * cos(a) + x * sin(a))
        }
        p.curve(to: pt(-0.98, 0.065), controlPoint1: pt(-0.22, 0.025), controlPoint2: pt(-0.025, 0.22))
        p.curve(to: pt(-0.98, -0.065), controlPoint1: pt(-1.065, 0.045), controlPoint2: pt(-1.065, -0.045))
    }
    p.close()
    var transform = AffineTransform.identity
    transform.translate(x: x, y: y)
    transform.scale(size)
    p.transform(using: transform)
    float(p, color(0x232160, 0.55), 7, 12, color(0xccccff))
    gradient(p, [0xffffff, 0xf5f5ff, 0xe2e1ff])
    stroke(p, 3, color(0xffffff, 0.74))
}

func render(_ size: Int, file: URL) throws {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
        bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let scale = CGFloat(size) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    let back = cap(100, 100, 824, 824, 188)
    float(back, color(0x141333, 0.35), 16, 20, color(0x302e76))
    gradient(back, [0x5752ac, 0x35317e, 0x5756c8, 0x44409d, 0x343178], angle: 0)
    stroke(back, 4, color(0x27225c, 0.78))
    let rim = cap(101, 130, 822, 793, 188)
    gradient(rim, [0xa09dff, 0x5853c0, 0x353186])
    let face = cap(131, 211, 762, 690, 159)
    float(face, color(0x252159, 0.85), 10, 28, color(0x363395))
    gradient(face, [0x9995ff, 0x726eeb, 0x5451cb, 0x4946b2], angle: -64)
    stroke(face, 7, color(0xe2dfff, 0.43))
    sparkle(x: 451, y: 513, size: 204)
    sparkle(x: 649, y: 698, size: 89)
    sparkle(x: 678, y: 381, size: 49)
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: file)
}

guard CommandLine.arguments.count == 2 else {
    fatalError("Pass the destination AppIcon.appiconset directory")
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
var variants = [[String: String]]()
for base in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let name = "Wipe-\(base)@\(scale)x.png"
        try render(base * scale, file: folder.appending(path: name))
        variants.append(["idiom": "mac", "size": "\(base)x\(base)", "scale": "\(scale)x", "filename": name])
    }
}
let data = try JSONSerialization.data(
    withJSONObject: ["images": variants, "info": ["author": "xcode", "version": 1]],
    options: [.prettyPrinted, .sortedKeys])
try data.write(to: folder.appending(path: "Contents.json"))
