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

    private static let functions = ["sun.min", "sun.max", "rectangle.3.group", "magnifyingglass", "mic", "moon",
                                    "backward.fill", "playpause.fill", "forward.fill", "speaker.slash.fill",
                                    "speaker.wave.1.fill", "speaker.wave.3.fill"]

    private static let shift = Dictionary(uniqueKeysWithValues: zip(
        "`1234567890-=[]\\;',./".map(String.init), "~!@#$%^&*()_+{}|:\"<>?".map(String.init)
    ))

    static let keyShadows = SurfaceArt.image(1376, 554) { context in
        context.translateBy(x: 688, y: 277)
        context.scaleBy(x: 50, y: 50)
        // Leave the two voids above the half-height arrow keys unlit.
        context.setFillColor(NSColor(white: 0.02, alpha: 0.94).cgColor)
        for key in keys where key.legend == "◀" || key.legend == "▶" {
            context.fill(key.frame.offsetBy(dx: 0, dy: 0.91).insetBy(dx: -0.13, dy: -0.10))
        }
        NSColor(white: 0.01, alpha: 0.6).setFill()
        for key in keys {
            let rim = key.frame.insetBy(dx: -0.05, dy: -0.05)
            NSBezierPath(roundedRect: rim, xRadius: 0.24, yRadius: 0.24).fill()
        }
    }

    static let legends = SurfaceArt.image(2752, 1108) { context in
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
            func icon(_ name: String, x: CGFloat = 0, y: CGFloat, size: CGFloat = 41) {
                guard let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(paletteColors: [.white])) else { return }
                let scale = size / max(icon.size.width, icon.size.height)
                let w = icon.size.width * scale
                let h = icon.size.height * scale
                icon.draw(in: CGRect(x: center.x + x - w / 2, y: center.y + y - h / 2, width: w, height: h))
            }
            if text.hasPrefix("F"), let number = Int(text.dropFirst()) {
                icon(functions[number - 1], y: 25)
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
                    icon("globe", x: -33, y: -33, size: 45)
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
