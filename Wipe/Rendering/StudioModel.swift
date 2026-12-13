import AppKit
import Metal
import RealityKit

@available(macOS 15, *)
final class StudioModel {
    static let glassOpacity: Float = 0.035
    let body = Entity()
    let hinge = Entity()
    let environment: EnvironmentResource
    let panelBounds: BoundingBox
    private let keyboard: Entity
    private var caps: PhysicallyBasedMaterial
    private var emission: Float?

    init(folder: URL) async throws {
        let root = try await Entity(contentsOf: folder.appending(path: "MacBookPro14.usdz"))
        guard let parts = root.findEntity(named: "MacBookPro"),
              let panel = parts.findEntity(named: "LidOLED"),
              let keys = parts.findEntity(named: "Keycaps"),
              let source = CGImageSourceCreateWithURL(folder.appending(path: "Atelier.hdr") as CFURL, nil),
              let sky = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldAllowFloat: true] as CFDictionary)
        else { throw CocoaError(.fileReadCorruptFile) }
        if #available(macOS 27, *) {
            environment = try await EnvironmentResource(equirectangular: sky, options: .init(specularCubeDimension: 128))
        } else {
            environment = try await EnvironmentResource(equirectangular: sky)
        }
        panelBounds = panel.visualBounds(relativeTo: nil)
        keyboard = keys
        body.addChild(root)
        body.addChild(hinge)
        hinge.position = StudioCamera.pivot

        func texture(_ name: String, _ kind: TextureResource.Semantic = .color) async throws -> MaterialParameters.Texture {
            let resource = try await TextureResource(contentsOf: folder.appending(path: name + ".png"),
                                                    options: .init(semantic: kind))
            let filter = MTLSamplerDescriptor()
            let grain = name == "AlloyNormal" || name == "AlloyRoughness"
            filter.sAddressMode = grain ? .repeat : .clampToEdge
            filter.tAddressMode = filter.sAddressMode
            filter.minFilter = .linear
            filter.magFilter = .linear
            filter.mipFilter = .linear
            filter.maxAnisotropy = switch name {
            case "Legends", "Perforation": 8
            case "AlloyNormal", "AlloyRoughness": 4
            default: 2
            }
            var map = MaterialParameters.Texture(resource, sampler: .init(filter))
            map.uvIndex = grain ? 1 : 0
            return map
        }

        func finish(_ hex: Int, _ metallic: Float, _ roughness: Float) -> PhysicallyBasedMaterial {
            let tint = NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                               blue: CGFloat(hex & 255) / 255, alpha: 1)
            var surface = PhysicallyBasedMaterial()
            surface.baseColor = .init(tint: tint)
            surface.metallic = .init(floatLiteral: metallic)
            surface.roughness = .init(floatLiteral: roughness)
            return surface
        }

        // The broad, weak dielectric reflection sits over a dyed metal
        // substrate. Keep the bead-blast detail out of the trackpad glass.
        var alloy = finish(0x3f4146, 0.94, 0.318)
        alloy.clearcoat = 0.08
        alloy.clearcoatRoughness = 0.435
        alloy.normal = .init(texture: try await texture("AlloyNormal", .normal))
        alloy.roughness = .init(texture: try await texture("AlloyRoughness", .scalar))
        alloy.ambientOcclusion = .init(texture: try await texture("DeckAO", .scalar))
        var pad = finish(0x37383e, 0.48, 0.46)
        pad.specular = 0.27
        var grille = finish(0xffffff, 0.94, 0.318)
        grille.baseColor.texture = try await texture("Perforation")
        // Both pieces share the black finish. Contact occlusion belongs to
        // the recess and only the legends on the caps emit light.
        var keyBlack = finish(0x101114, 0, 0.62)
        keyBlack.specular = 0.04
        var well = keyBlack
        well.ambientOcclusion = .init(texture: try await texture("WellAO", .scalar))
        // The legends are a single linear-coverage emission mask. Doubling
        // them in the base colour made glyphs bloom and bleed into the sides.
        caps = keyBlack
        caps.roughness = .init(texture: try await texture("KeyRoughness", .scalar))
        caps.emissiveColor = .init(color: .black, texture: try await texture("Legends"))
        var sensor = finish(0x101114, 0, 0.345)
        sensor.specular = 0.105
        var lining = finish(0x232428, 0.28, 0.50)
        lining.specular = 0.08
        var socket = finish(0x050507, 0, 0.78)
        socket.specular = 0.04
        // The OLED backing and bezel share a black matrix. The Metal
        // resolve adds emission once, after filtering the glass reflections.
        var glass = finish(0x070a13, 0, 0.075)
        glass.blending = .transparent(opacity: .init(floatLiteral: Self.glassOpacity))
        glass.specular = 0.16
        glass.clearcoat = 0.12
        glass.clearcoatRoughness = 0.115
        var aperture = finish(0x010102, 0, 0.45)
        aperture.specular = 0.0
        var border = finish(0x060609, 0, 0.32)
        border.specular = 0.025
        // The front lip is narrower than two pixels in the default view.
        // Broaden its reflection and keep the gasket matte at grazing angles.
        var gasket = finish(0x121215, 0, 0.70)
        gasket.specular = 0.05
        var clutch = finish(0x17171a, 0.04, 0.66)
        clutch.specular = 0.05
        var lidRim = finish(0x4d4f55, 0.82, 0.49)
        lidRim.ambientOcclusion = .init(texture: try await texture("LidAO", .scalar))
        var inset = finish(0x2c2d30, 0.16, 0.52)
        inset.specular = 0.09
        let surfaces: [String: PhysicallyBasedMaterial] = [
            "Alloy": alloy, "DiamondCut": finish(0x595c61, 0.85, 0.418),
            "Seal": finish(0x19191c, 0.03, 0.63), "Trackpad": pad, "Speaker": grille,
            "PortLining": lining,
            "Hinge": clutch, "KeyWell": well, "Keycaps": caps,
            "Index": inset, "Ceramic": sensor,
            "Socket": socket, "Contacts": finish(0x937447, 0.71, 0.41),
            "LidAlloy": lidRim, "LidSeal": gasket,
            "LidBezel": border, "LidOLED": border, "LidGlass": glass,
            "LidIsland": aperture, "LidLens": finish(0x090e1b, 0.26, 0.28),
            "LidCoating": finish(0x1e3459, 0.38, 0.22)
        ]
        for (name, surface) in surfaces {
            guard let part = parts.findEntity(named: name), var model = part.components[ModelComponent.self]
            else { throw CocoaError(.fileReadCorruptFile) }
            model.materials = [surface]
            part.components.set(model)
            if name.hasPrefix("Lid") { part.setParent(hinge, preservingWorldTransform: true) }
        }

        var contact = UnlitMaterial()
        contact.color = .init(tint: .white, texture: try await texture("Contact"))
        contact.blending = .transparent(opacity: 1.0)
        let plane = ModelEntity(mesh: .generatePlane(width: 0.468, depth: 0.36), materials: [contact])
        plane.position.y = -0.0114
        body.addChild(plane)
    }

    func updateLegends(intensity: Float) {
        guard intensity != emission else { return }
        emission = intensity
        caps.emissiveIntensity = intensity
        keyboard.components[ModelComponent.self]?.materials = [caps]
    }
}
