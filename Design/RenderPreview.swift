import AppKit
import Metal

/// Run from the project root. Generate review stills with the same renderer
/// as the interactive view, independent of the current desktop appearance.
@main
struct RenderPreview {
    static func main() async throws {
        _ = NSApplication.shared
        let output = URL(filePath: CommandLine.arguments.dropFirst().first ?? "build/Previews")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let renderer = try await StudioRenderer(folder: URL(filePath: "Wipe/Studio"))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: 1700, height: 1280, mipmapped: false
        )
        descriptor.usage = [.shaderWrite, .shaderRead]
        descriptor.storageMode = .shared
        guard let surface = renderer.device.makeTexture(descriptor: descriptor)
        else { throw StudioRenderer.StudioError.renderTargetUnavailable }
        for mode in CleaningMode.allCases {
            try capture(.init(mode), renderer, surface, output, mode.rawValue)
        }
        var magnified = StudioPose(.both)
        magnified.values.w = 1.43
        try capture(magnified, renderer, surface, output, "magnified")
        var ports = StudioPose(.both)
        ports.values = [8, -71, -10, 1]
        try capture(ports, renderer, surface, output, "ports")
        ports.values.y = 71
        try capture(ports, renderer, surface, output, "left-ports")
        var detail = StudioPose(.keyboard)
        detail.values = [65, -6, 3, 2.5]
        try capture(detail, renderer, surface, output, "detail")
    }

    private static func capture(_ pose: StudioPose, _ renderer: StudioRenderer, _ surface: MTLTexture,
                                _ directory: URL, _ name: String) throws {
        let frame = try renderer.draw(pose: pose, into: surface)
        frame.waitUntilCompleted()
        if let error = frame.error { throw error }
        let w = surface.width, h = surface.height
        guard let bitmap = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
              let bytes = bitmap.data else { throw CocoaError(.fileWriteUnknown) }
        surface.getBytes(bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        bitmap.setBlendMode(.destinationOver)
        bitmap.setFillColor(red: 0.13, green: 0.13, blue: 0.15, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: w, height: h))
        guard let image = bitmap.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: directory.appending(path: "Wipe-Studio-\(name).png"))
    }
}
