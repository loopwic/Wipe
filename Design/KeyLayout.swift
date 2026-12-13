import AppKit

/// ANSI layout for the 14-inch laptop model. Rows are
/// 14.5 key pitches wide. The split inverted-T cluster has four actual switches.
enum KeyLayout {
    static let width: CGFloat = 27.52
    static let height: CGFloat = 11.08
    struct Key {
        let frame: CGRect
        let legend: String
    }

    private static let rows = [
        ["esc", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "touchID"],
        ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "⌫"],
        ["⇥", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", "\\"],
        ["⇪", "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'", "↩"],
        ["⇧", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/", "⇧"],
        ["fn", "control", "option", "command", "", "command", "option", "◀", "▲", "▶"]
    ]

    private static let widths: [[CGFloat]] = [
        [1.5] + Array(repeating: 1, count: 13),
        Array(repeating: 1, count: 13) + [1.5],
        [1.5] + Array(repeating: 1, count: 13),
        [1.75] + Array(repeating: 1, count: 11) + [1.75],
        [2.25] + Array(repeating: 1, count: 10) + [2.25],
        [1, 1, 1, 1.25, 5, 1.25, 1, 1, 1, 1]
    ]

    static let keys: [Key] = {
        var keys = [Key]()
        let rowHeight = height / 6
        for (row, symbols) in rows.enumerated() {
            var x = -width / 2
            for (index, symbol) in symbols.enumerated() {
                let w = width / 14.5 * widths[row][index]
                let y = height / 2 - rowHeight * CGFloat(row + 1)
                let cell = CGRect(x: x, y: y, width: w, height: rowHeight)
                let frame = cell.insetBy(dx: 0.103, dy: 0.105)
                if row == 5 && index >= 7 {
                    var lower = frame
                    lower.size.height = (frame.height - 0.095) / 2
                    if symbol == "▲" {
                        keys.append(Key(frame: lower, legend: "▼"))
                        lower.origin.y = frame.maxY - lower.height
                    }
                    keys.append(Key(frame: lower, legend: symbol))
                } else {
                    keys.append(Key(frame: frame, legend: symbol))
                }
                x += w
            }
        }
        return keys
    }()

    /// The function row and fn key are baked into both texture atlases.
    /// Draw each mark in a local 40-unit square, with the origin at its centre.
    private enum Mark {
        case dim, bright, windows, search, microphone, crescent
        case rewind, playPause, fastForward, mute, quieter, louder, globe

        func draw(in context: CGContext, at center: CGPoint, size: CGFloat = 40) {
            context.saveGState()
            defer { context.restoreGState() }
            context.translateBy(x: center.x, y: center.y)
            context.scaleBy(x: size / 40, y: size / 40)
            context.setFillColor(gray: 1, alpha: 1)
            context.setStrokeColor(gray: 1, alpha: 1)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setLineWidth(2.5)

            func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
                context.move(to: CGPoint(x: x1, y: y1))
                context.addLine(to: CGPoint(x: x2, y: y2))
                context.strokePath()
            }

            func panel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) {
                let frame = CGRect(x: x, y: y, width: width, height: height)
                context.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.strokePath()
            }

            func play(_ x: CGFloat) {
                context.move(to: CGPoint(x: x, y: 9.5))
                context.addLine(to: CGPoint(x: x + 16, y: 0))
                context.addLine(to: CGPoint(x: x, y: -9.5))
                context.closePath()
                context.setLineWidth(2.2)
                context.drawPath(using: .fillStroke)
            }

            switch self {
            case .dim, .bright:
                context.setLineWidth(self == .dim ? 2.8 : 2.4)
                context.strokeEllipse(in: CGRect(x: -7.5, y: -7.5, width: 15, height: 15))
                for _ in 0..<8 {
                    if self == .dim {
                        context.fillEllipse(in: CGRect(x: -1.75, y: 13, width: 3.5, height: 3.5))
                    } else {
                        line(0, 12, 0, 16)
                    }
                    context.rotate(by: .pi / 4)
                }
            case .windows:
                context.setLineWidth(1.6)
                panel(-16, -10, 13, 20, radius: 2.2)
                panel(1, 2, 15, 8, radius: 1.7)
                panel(1, -10, 15, 8, radius: 1.7)
            case .search:
                context.setLineWidth(3)
                context.strokeEllipse(in: CGRect(x: -16, y: -7, width: 23, height: 23))
                context.setLineWidth(3.6)
                line(4, -4, 15, -15)
            case .microphone:
                context.setLineWidth(2.7)
                panel(-5.5, -3.5, 11, 20, radius: 5.5)
                context.move(to: CGPoint(x: -11, y: 3))
                context.addLine(to: CGPoint(x: -11, y: 1))
                context.addArc(center: CGPoint(x: 0, y: 1), radius: 11, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
                context.addLine(to: CGPoint(x: 11, y: 3))
                context.strokePath()
                line(0, -10, 0, -16)
                line(-7, -16, 7, -16)
            case .crescent:
                let angle = CGFloat.pi * 0.6
                let tip = CGPoint(x: 16 * cos(angle), y: 16 * sin(angle))
                context.setLineWidth(2.65)
                context.addArc(center: .zero, radius: 16, startAngle: angle, endAngle: 1.9 * .pi, clockwise: false)
                context.addCurve(to: tip, control1: CGPoint(x: 2, y: -8), control2: CGPoint(x: -8, y: 2))
                context.closePath()
                context.strokePath()
            case .rewind, .fastForward:
                if self == .rewind { context.scaleBy(x: -1, y: 1) }
                play(-17)
                play(1)
            case .playPause:
                context.scaleBy(x: 0.95, y: 0.95)
                play(-16)
                context.setLineWidth(4.5)
                line(6, -8, 6, 8)
                line(15, -8, 15, 8)
            case .mute, .quieter, .louder:
                let scale: CGFloat = switch self {
                case .quieter: 1.025
                case .mute: 0.84
                default: 0.76
                }
                context.saveGState()
                context.translateBy(x: self == .louder ? -17 : -15, y: 0)
                context.scaleBy(x: scale, y: scale)
                context.move(to: CGPoint(x: 0, y: 5))
                context.addLine(to: CGPoint(x: 7, y: 5))
                context.addLine(to: CGPoint(x: 17, y: 14))
                context.addLine(to: CGPoint(x: 17, y: -14))
                context.addLine(to: CGPoint(x: 7, y: -5))
                context.addLine(to: CGPoint(x: 0, y: -5))
                context.closePath()
                context.drawPath(using: .fillStroke)
                context.restoreGState()
                if self == .mute {
                    line(5, 5, 15, -5)
                    line(5, -5, 15, 5)
                } else {
                    context.setLineWidth(self == .quieter ? 3 : 1.8)
                    let radii: [CGFloat] = self == .quieter ? [11] : [7, 13, 19]
                    for radius in radii {
                        let origin = CGPoint(x: self == .quieter ? 3 : -3, y: 0)
                        context.addArc(center: origin, radius: radius, startAngle: -0.59, endAngle: 0.59, clockwise: false)
                        context.strokePath()
                    }
                }
            case .globe:
                context.setLineWidth(2.48)
                context.strokeEllipse(in: CGRect(x: -16, y: -16, width: 32, height: 32))
                context.strokeEllipse(in: CGRect(x: -7.5, y: -16, width: 15, height: 32))
                line(-16, 0, 16, 0)
                for y: CGFloat in [-9, 9] {
                    context.move(to: CGPoint(x: -13, y: y))
                    context.addQuadCurve(to: CGPoint(x: 13, y: y), control: CGPoint(x: 0, y: y * 0.64))
                    context.strokePath()
                }
            }
        }
    }

    private static let functions: [Mark] = [
        .dim, .bright, .windows, .search, .microphone, .crescent,
        .rewind, .playPause, .fastForward, .mute, .quieter, .louder
    ]

    private static let shift = Dictionary(uniqueKeysWithValues: zip(
        "`1234567890-=[]\\;',./".map(String.init), "~!@#$%^&*()_+{}|:\"<>?".map(String.init)
    ))

    static let legends = makeImage(2752, 1108) { context in
        context.translateBy(x: 1376, y: 554)
        for key in keys {
            let center = CGPoint(x: key.frame.midX * 100, y: key.frame.midY * 100)
            let text = key.legend
            let left = center.x < 0
            let edge = (left ? 1 : -1) * (47 - key.frame.width * 50)
            func printLegend(_ string: String, _ size: CGFloat, x: CGFloat = 0, y: CGFloat = 0) {
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: size, weight: .regular),
                    .foregroundColor: NSColor(white: 0.96, alpha: 1)
                ]
                let bounds = string.size(withAttributes: attributes)
                string.draw(at: CGPoint(x: center.x + x - bounds.width / 2, y: center.y + y - bounds.height / 2),
                            withAttributes: attributes)
            }
            if text.hasPrefix("F"), let number = Int(text.dropFirst()) {
                functions[number - 1].draw(in: context, at: CGPoint(x: center.x, y: center.y + 25))
                printLegend(text, 24, y: -45)
            } else if let alternate = shift[text] {
                printLegend(alternate, 43, y: 35)
                printLegend(text, 48, y: -33)
            } else {
                switch text {
                case "touchID", "": break
                case "esc": printLegend(text, 35, x: edge + 13, y: -42)
                case "⇥", "⇪", "⇧", "↩", "⌫": printLegend(text, 42, x: edge, y: -38)
                case "fn":
                    Mark.globe.draw(in: context, at: CGPoint(x: center.x - 33, y: center.y - 33), size: 45)
                    printLegend(text, 36, x: 36, y: -37)
                case "control", "option", "command":
                    let glyph = ["control": "⌃", "option": "⌥", "command": "⌘"][text] ?? ""
                    printLegend(glyph, 42, x: edge, y: 36)
                    printLegend(text, 34, y: -37)
                case "◀", "▲", "▼", "▶": printLegend(text, 25)
                default: printLegend(text, 55)
                }
            }
        }
    }
}
func makeImage(_ width: Int, _ height: Int, drawing: (CGContext) -> Void) -> CGImage {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { preconditionFailure("Cannot allocate model texture") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        drawing(context)
        NSGraphicsContext.restoreGraphicsState()
        guard let image = context.makeImage() else { preconditionFailure("Cannot render model texture") }
        return image
    }


let root = URL(fileURLWithPath: CommandLine.arguments[1])
let data = KeyLayout.keys.map { key in
    ["x": key.frame.midX, "y": key.frame.midY, "w": key.frame.width, "h": key.frame.height,
     "legend": key.legend] as [String: Any]
}
try JSONSerialization.data(withJSONObject: data, options: [.sortedKeys]).write(to: root.appending(path: "keys.json"))
try NSBitmapImageRep(cgImage: KeyLayout.legends).representation(using: .png, properties: [:])?
    .write(to: root.appending(path: "Legends.png"))
