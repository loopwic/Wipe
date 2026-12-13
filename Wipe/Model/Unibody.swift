import SceneKit

/// 14-inch MacBook Pro model, in centimetres. The offsets, fillets
/// and port profiles are visual approximations.
enum Unibody {
    static let width: CGFloat = 31.08
    static let depth: CGFloat = 21.63
    static let height: CGFloat = 1.50
    static let displaySize = CGSize(width: 30.24, height: 19.86)
    static let hingeY: CGFloat = 10.44
    static let lidLength: CGFloat = 21.25
    static let radius: CGFloat = 1.14
    static let keyboardY: CGFloat = 3.49
    static let trackpadY: CGFloat = -6.40
    static let keyboard = CGRect(x: -13.97, y: keyboardY - 5.734, width: 27.94, height: 11.468)
    static let trackpad = CGRect(x: -6.24, y: trackpadY - 3.90, width: 12.48, height: 7.80)

    /// A swept enclosure with a short break at the upper edge and a much
    /// broader radius underneath. The finger scoop is part of the actual rim.
    static func shell(_ metal: SCNMaterial) -> SCNNode {
        let node = SCNNode()
        let bottom: CGFloat = -1.0
        let roll: CGFloat = 0.445
        var rings: [[SCNVector3]] = []
        for step in 0...16 {
            let angle = CGFloat(step) / 16 * .pi / 2
            let inset = roll * (1 - sin(angle))
            rings.append(outline(inset: inset, z: bottom + roll * (1 - cos(angle)), scoop: 0))
        }
        rings.append(outline(inset: 0, z: -0.39, scoop: 0))
        for i in 1...9 {
            let t = CGFloat(i) / 9
            rings.append(outline(inset: 0, z: -0.39 + 0.33 * t, scoop: 0.34 * sqrt(t)))
        }
        for step in 1...6 {
            let angle = CGFloat(step) / 6 * .pi / 2
            rings.append(outline(inset: 0.06 * (1 - cos(angle)), z: -0.06 + 0.06 * sin(angle), scoop: 0.34))
        }

        let count = rings[0].count
        var vertices = rings.flatMap { $0 }
        var normals: [SCNVector3] = []
        var indices: [UInt32] = []
        var vents: [UInt32] = []
        // Each straight flank has four added columns for the two lips of
        // the intake. Its centre two columns are set back on the lower roll.
        let right = segments
        let left = segments * 3 + 6
        for i in rings.indices {
            for j in 0..<count {
                let next = (j + 1) % count
                let tangent = SIMD3<Float>(rings[i][next]) - SIMD3<Float>(rings[i][(j + count - 1) % count])
                let rise = SIMD3<Float>(rings[min(i + 1, rings.count - 1)][j])
                    - SIMD3<Float>(rings[max(i - 1, 0)][j])
                let n = simd_normalize(simd_cross(tangent, rise))
                normals.append(SCNVector3(n))
                guard i < rings.count - 1 else { continue }
                // The flat flanks are built separately with actual port openings.
                let strip = j < left ? j - right : j - left
                if (0...4).contains(strip) && (16...25).contains(i) { continue }
                if (2...3).contains(strip) && (12...13).contains(i) {
                    // Recess the floor after computing the uninterrupted shell normals.
                    vertices[i * count + j].x += j < left ? -0.11 : 0.11
                }
                let a = UInt32(i * count + j)
                let b = UInt32(i * count + next)
                let stride = UInt32(count)
                let face = [a, b, a + stride, b, b + stride, a + stride]
                if (1...3).contains(strip) && (11...13).contains(i) {
                    vents += face
                } else {
                    indices += face
                }
            }
        }
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
            elements: [indices, vents].map { SCNGeometryElement(indices: $0, primitiveType: .triangles) }
        )
        geometry.materials = [metal, MacBook.material(0x060709, specular: 0)]
        node.addChildNode(SCNNode(geometry: geometry))

        let top = NSBezierPath()
        if let last = rings.last {
            for (index, point) in last.enumerated() {
                let p = CGPoint(x: point.x, y: point.y)
                if index == 0 { top.move(to: p) } else { top.line(to: p) }
            }
        }
        top.close()
        top.windingRule = .evenOdd
        top.append(NSBezierPath(roundedRect: keyboard, xRadius: 0.43, yRadius: 0.43).reversed)
        top.append(NSBezierPath(roundedRect: trackpad, xRadius: 0.51, yRadius: 0.51).reversed)
        // End the deck skin above the highest aperture. A deeper extrusion
        // would show a strip of bright metal through the HDMI opening.
        node.addChildNode(extrude(top, depth: 0.08, metal), at: (0, 0, -0.04))
        node.addChildNode(MacBook.slab(width - 2 * roll, depth - 2 * roll, 0.018,
                                       radius: radius - roll, surface: metal), at: (0, 0, bottom + 0.009))
        return node
    }

    private static let segments = 32

    private static func outline(inset: CGFloat, z: CGFloat, scoop: CGFloat) -> [SCNVector3] {
        var ring = [SCNVector3]()
        let halfWidth = width / 2 - radius
        let halfDepth = depth / 2 - radius
        for corner in 0..<4 {
            let x = corner < 2 ? halfWidth : -halfWidth
            let y = (corner == 0 || corner == 3) ? -halfDepth : halfDepth
            for step in 0...segments {
                let angle = (CGFloat(corner - 1) + CGFloat(step) / CGFloat(segments)) * .pi / 2
                ring.append(SCNVector3(x + (radius - inset) * cos(angle),
                                       y + (radius - inset) * sin(angle), z))
            }
            if corner == 0 || corner == 2 {
                let side: CGFloat = corner == 0 ? 1 : -1
                for offset: CGFloat in [-4.38, -4.33, 4.33, 4.38] {
                    ring.append(SCNVector3(side * (width / 2 - inset), -1.815 + side * offset, z))
                }
            }
        }
        for i in -64...64 {
            let x = CGFloat(i) / 64 * 3.1
            let t = min(1, max(0, (2.79 - abs(x)) / 0.39))
            ring.append(SCNVector3(x, -depth / 2 + inset + scoop * t * t * (3 - 2 * t), z))
        }
        return ring
    }

    static func extrude(_ path: NSBezierPath, depth: CGFloat, _ surface: SCNMaterial) -> SCNNode {
        path.flatness = 0.003
        let shape = SCNShape(path: path, extrusionDepth: depth)
        shape.materials = [surface]
        return SCNNode(geometry: shape)
    }
}
