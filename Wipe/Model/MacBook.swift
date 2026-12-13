import SceneKit

/// Both halves are assembled face up in local XY coordinates. The hinge
/// rotates independently of the camera, using the rear edge as its pivot.
final class MacBook {
    let body = SCNNode()
    let hinge = SCNNode()
    private let display = SCNMaterial()
    private let legends = plane(KeyLayout.width, KeyLayout.height, texture: KeyLayout.legends)
    private let aluminum = material(0x3f4146, specular: 0.11)
    private let black = material(0x08090b, specular: 0.07)

    init() {
        let deck = Unibody.shell(Finishes.aluminum())
        deck.eulerAngles.x = -.pi / 2
        body.addChildNode(deck)
        Unibody.flanks(on: body, metal: aluminum)
        buildDeck(on: deck)
        let keyboard = SCNNode()
        keyboard.name = "keyboard"
        deck.addChildNode(keyboard, at: (0, Unibody.keyboardY, 0))
        buildKeyboard(on: keyboard)
        hinge.name = "display"
        body.addChildNode(hinge, at: (0, 0.03, -Unibody.hingeY))
        buildDisplay()
    }

    private func buildDeck(on deck: SCNNode) {
        let pad = Unibody.trackpad
        deck.addChildNode(Self.slab(pad.width, pad.height, 0.07, radius: 0.51, surface: black),
                          at: (0, pad.midY, -0.109))
        deck.addChildNode(Self.slab(pad.width - 0.077, pad.height - 0.077, 0.072,
                                    radius: 0.48, bevel: 0.022, surface: Finishes.aluminum(trackpad: true)),
                          at: (0, pad.midY, -0.046))
        deck.addChildNode(Self.slab(23.84, 0.68, 0.07, radius: 0.21, bevel: 0.025, surface: black),
                          at: (0, 10.335, -0.015))
        for side: CGFloat in [-1, 1] {
            let grille = Self.plane(1.26, 10.66, texture: SurfaceArt.grille)
            deck.addChildNode(grille, at: (side * 14.75, Unibody.keyboardY, 0.01))
            for y: CGFloat in [-8.49, 8.49] {
                deck.addChildNode(Self.slab(1.83, 1.83, 0.138, radius: 0.91, bevel: 0.065, surface: black),
                                  at: (side * 12.89, y, -1.061))
            }
        }
        let shadow = Self.plane(54, 38, texture: SurfaceArt.shadow)
        shadow.castsShadow = false
        deck.addChildNode(shadow, at: (0, -0.15, -1.15))
    }

    private func buildDisplay() {
        let height = Unibody.lidLength
        let size = Unibody.displaySize
        let top = height - 0.42
        hinge.addChildNode(Self.slab(Unibody.width, height, 0.309, radius: 1.16, bevel: 0.116, surface: aluminum),
                           at: (0, height / 2, 0))
        hinge.addChildNode(Self.slab(30.96, height - 0.12, 0.054, radius: 1.12, bevel: 0.022, surface: black),
                           at: (0, height / 2, 0.18))
        let panel = SCNPlane(width: size.width, height: size.height)
        panel.cornerRadius = 0.78
        panel.cornerSegmentCount = 36
        display.lightingModel = .constant
        display.diffuse.contents = SurfaceArt.wallpaper
        display.diffuse.mipFilter = .linear
        display.diffuse.maxAnisotropy = 8
        panel.materials = [display]
        hinge.addChildNode(SCNNode(geometry: panel), at: (0, top - size.height / 2, 0.21))

        // The island floats below the top bezel. The camera and optical coating
        // are separate surfaces, so the pin highlight changes while orbiting.
        let island = Self.slab(1.18, 0.564, 0.005, radius: 0.281, surface: Self.material(0x010102, specular: 0))
        island.name = "Dynamic Island"
        hinge.addChildNode(island, at: (0, top - 0.49, 0.221))
        island.addChildNode(Self.slab(0.26, 0.26, 0.008, radius: 0.129, surface: Self.material(0x101217)),
                            at: (0, 0, 0.009))
        island.addChildNode(Self.slab(0.174, 0.174, 0.006, radius: 0.086, surface: Self.material(0x080c1b, specular: 0.8)),
                            at: (0, 0, 0.016))
        island.addChildNode(Self.slab(0.054, 0.037, 0.004, radius: 0.017, surface: Self.material(0x364069)),
                            at: (-0.025, 0.03, 0.022))
    }

    private func buildKeyboard(on keyboard: SCNNode) {
        let well = Unibody.keyboard
        let keyBlack = Self.material(0x101114, specular: 0.04)
        keyboard.addChildNode(Self.slab(well.width, well.height, 0.05, radius: 0.43, surface: black),
                              at: (0, 0, -0.128))
        keyboard.addChildNode(Self.slab(well.width - 0.18, well.height - 0.18, 0.028,
                                        radius: 0.37, surface: keyBlack), at: (0, 0, -0.09))
        keyboard.addChildNode(Self.plane(KeyLayout.width, KeyLayout.height, texture: KeyLayout.keyShadows),
                              at: (0, 0, -0.075))
        struct KeySize: Hashable { let width, height: CGFloat }
        var shapes: [KeySize: SCNNode] = [:]
        for key in KeyLayout.keys {
            let rect = key.frame
            let shapeID = KeySize(width: rect.width, height: rect.height)
            let template = shapes[shapeID] ?? Self.slab(
                rect.width, rect.height, 0.135, radius: 0.205, bevel: 0.06, surface: keyBlack
            )
            shapes[shapeID] = template
            let cap = template.clone()
            keyboard.addChildNode(cap, at: (rect.midX, rect.midY, -0.006))
            switch key.legend {
            case "touchID":
                let rim = Self.material(0x24252a, specular: 0.05)
                let sensor = Self.material(0x0e1013, specular: 0.035)
                sensor.shininess = 0.32
                cap.addChildNode(Self.slab(1.03, 1.03, 0.016, radius: 0.514, bevel: 0.007, surface: rim),
                                 at: (0, 0, 0.0685))
                cap.addChildNode(Self.slab(0.966, 0.966, 0.019, radius: 0.482, bevel: 0.008, surface: sensor),
                                 at: (0, 0, 0.075))
            case "F", "J":
                cap.addChildNode(Self.slab(0.36, 0.054, 0.025, radius: 0.026, surface: Self.material(0x44454a)),
                                 at: (0, -0.55, 0.073))
            case "⇪":
                cap.addChildNode(Self.slab(0.114, 0.114, 0.016, radius: 0.056, surface: Self.material(0x78797c)),
                                 at: (-1.09, 0.45, 0.07))
            default: break
            }
        }
        keyboard.addChildNode(legends, at: (0, 0, 0.067))
    }

    func highlight(mode: CleaningMode, locked: Bool) {
        display.multiply.contents = NSColor(white: mode.coversScreens ? 1 : 0.64, alpha: 1)
        legends.opacity = locked ? 0.1 : (mode.locksKeys ? 1 : 0.6)
    }

    static func material(_ hex: UInt32, specular: CGFloat = 0.12) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = NSColor(rgb: hex)
        material.specular.contents = NSColor(white: specular, alpha: 1)
        material.shininess = 0.52
        return material
    }

    static func slab(_ w: CGFloat, _ h: CGFloat, _ depth: CGFloat, radius: CGFloat,
                             bevel: CGFloat = 0, surface: SCNMaterial) -> SCNNode {
        let path = NSBezierPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h),
                                xRadius: radius, yRadius: radius)
        path.flatness = 0.002
        let geometry = SCNShape(path: path, extrusionDepth: depth)
        geometry.chamferRadius = bevel
        geometry.chamferMode = .both
        geometry.materials = [surface]
        return SCNNode(geometry: geometry)
    }

    private static func plane(_ w: CGFloat, _ h: CGFloat, texture: CGImage) -> SCNNode {
        let geometry = SCNPlane(width: w, height: h)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = texture
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 8
        material.writesToDepthBuffer = false
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }
}

extension SCNNode {
    func addChildNode(_ child: SCNNode, at point: (CGFloat, CGFloat, CGFloat)) {
        child.position = SCNVector3(point.0, point.1, point.2)
        addChildNode(child)
    }
}
