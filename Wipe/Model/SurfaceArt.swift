import AppKit

/// Original textures created locally from vectors, with no asset downloads.
enum SurfaceArt {
    static func image(_ width: Int, _ height: Int, drawing: (CGContext) -> Void) -> CGImage {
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

    static let wallpaper = image(1500, 976) { context in
        let bounds = CGRect(x: 0, y: 0, width: 1500, height: 976)
        NSGradient(colors: [NSColor(rgb: 0x080a18), NSColor(rgb: 0x373378), NSColor(rgb: 0x676dc6)])?
            .draw(in: bounds, angle: 58)
        // A series of fine arcs like light diffracting across a curved sheet.
        for band in 0..<3 {
            context.saveGState()
            context.translateBy(x: 750, y: 488)
            context.rotate(by: [-0.25, 0.04, 0.27][band])
            context.translateBy(x: -750, y: -488)
            let offset: CGFloat = [200, 30, -165][band]
            let tint = [NSColor(rgb: 0x7c75ff), NSColor(rgb: 0xaaa1ff), NSColor(rgb: 0x718df9)][band]
            for step in 0...220 {
                let t = CGFloat(step) / 220
                let y = 520 + offset - 660 * t
                let line = NSBezierPath()
                line.move(to: CGPoint(x: -300, y: y - 440))
                line.curve(to: CGPoint(x: 1810, y: y + 440),
                           controlPoint1: CGPoint(x: 760, y: y - 660 + t * 950),
                           controlPoint2: CGPoint(x: 680, y: y + 780 - t * 510))
                let fade = pow(1 - t, 3)
                tint.withAlphaComponent(0.03 + fade * 0.72).setStroke()
                line.lineWidth = step.isMultiple(of: 5) ? 3 : 1.8
                line.stroke()
            }
            context.restoreGState()
        }
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.09), .clear, .clear])?
            .draw(in: bounds, angle: -124)
    }

    static let grille = image(78, 665) { context in
        context.setFillColor(NSColor(white: 0.06, alpha: 0.85).cgColor)
        for row in 0..<133 {
            for col in 0..<15 {
                context.fillEllipse(in: CGRect(x: col * 5 + (row % 2) * 2 + 1, y: row * 5 + 1, width: 3, height: 3))
            }
        }
    }

    static let shadow = image(768, 512) { context in
        context.scaleBy(x: 1.5, y: 1)
        let stops = [0.6, 0.5, 0.21, 0.02, 0].map { NSColor(white: 0, alpha: $0).cgColor }
        if let gradient = CGGradient(colorsSpace: nil, colors: stops as CFArray, locations: nil) {
            let center = CGPoint(x: 256, y: 256)
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                       endCenter: center, endRadius: 256, options: [])
        }
    }
}

extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
