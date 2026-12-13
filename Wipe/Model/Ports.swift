import SceneKit

extension Unibody {
    enum Port {
        case magSafe, thunderbolt, audio, hdmi, sd

        var dimensions: (width: CGFloat, height: CGFloat, radius: CGFloat) {
            switch self {
            case .magSafe: (1.58, 0.31, 0.154)
            case .thunderbolt: (0.88, 0.29, 0.144)
            case .audio: (0.366, 0.366, 0.183)
            case .hdmi: (1.43, 0.435, 0.06)
            case .sd: (2.52, 0.248, 0.034)
            }
        }

        func aperture(at x: CGFloat, _ y: CGFloat) -> NSBezierPath {
            let (w, h, radius) = dimensions
            if self == .hdmi {
                let path = NSBezierPath()
                path.move(to: CGPoint(x: x - w / 2, y: y + h / 2))
                path.line(to: CGPoint(x: x - w / 2, y: y - 0.07))
                path.line(to: CGPoint(x: x - w / 2 + 0.15, y: y - h / 2))
                path.line(to: CGPoint(x: x + w / 2 - 0.15, y: y - h / 2))
                path.line(to: CGPoint(x: x + w / 2, y: y - 0.07))
                path.line(to: CGPoint(x: x + w / 2, y: y + h / 2))
                path.close()
                return path
            }
            let rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
            return NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        }
    }

    static func flanks(on body: SCNNode, metal: SCNMaterial) {
        let cavity = MacBook.material(0x060709, specular: 0.01)
        let connector = MacBook.material(0x26272b, specular: 0.04)
        let pins = MacBook.material(0x937d54, specular: 0.12)
        let length = depth - 2 * radius
        for sign: CGFloat in [-1, 1] {
            let side = SCNNode()
            side.eulerAngles.y = sign * .pi / 2
            body.addChildNode(side, at: (sign * width / 2, 0, 0))
            let strip = NSBezierPath(rect: CGRect(x: -length / 2, y: -0.555, width: length, height: 0.495))
            strip.windingRule = .evenOdd
            let openings: [(Port, CGFloat)] = sign < 0
                ? [(.magSafe, 2.45), (.thunderbolt, 4.12), (.thunderbolt, 5.52), (.audio, 6.79)]
                : [(.hdmi, 2.50), (.thunderbolt, 4.20), (.sd, 6.50)]
            for (port, offset) in openings {
                // Local +Z faces out on both flanks. Mirror only the offset
                // along the side, keeping HDMI's narrow corners at the bottom.
                let x = sign * (depth / 2 - offset)
                let y: CGFloat = -0.31
                let path = port.aperture(at: x, y)
                strip.append(path.reversed)
                let inside = port == .magSafe ? connector : cavity
                let recess: CGFloat = port == .magSafe ? 0.085 : 0.17
                side.addChildNode(extrude(path, depth: 0.02, inside), at: (0, 0, -recess - 0.01))
                switch port {
                case .hdmi, .thunderbolt:
                    let tongue = MacBook.slab(port == .hdmi ? 1.03 : 0.62, 0.062, 0.064,
                                               radius: 0.03, surface: connector)
                    side.addChildNode(tongue, at: (x, y, -0.14))
                case .magSafe:
                    side.addChildNode(MacBook.slab(1.03, 0.145, 0.021, radius: 0.07, surface: cavity),
                                      at: (x, y, -0.07))
                    for index in -2...2 {
                        side.addChildNode(MacBook.slab(0.055, 0.055, 0.032, radius: 0.027, surface: pins),
                                          at: (x + 0.168 * CGFloat(index), y, -0.046))
                    }
                case .sd, .audio:
                    break
                }
            }
            // A thin aluminum return leads into a dark, recessed lining.
            // Both follow the actual opening, including the HDMI chamfers.
            side.addChildNode(extrude(strip, depth: 0.018, metal), at: (0, 0, -0.009))
            side.addChildNode(extrude(strip, depth: 0.152, cavity), at: (0, 0, -0.094))
        }
    }
}
