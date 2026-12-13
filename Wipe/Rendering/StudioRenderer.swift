import MetalKit
import QuartzCore
import RealityKit

@available(macOS 15, *)
final class StudioRenderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLComputePipelineState
    private let wallpaper: MTLTexture
    private let renderer: RealityRenderer
    private let model: StudioModel
    private let camera = Entity()
    private let rendered: MTLEvent
    private let resolved: MTLEvent
    private var frame: UInt64 = 0
    private var canvas: MTLTexture?
    private var accumulation: MTLTexture?
    private var lastFrame: MTLCommandBuffer?
    var isBusy: Bool {
        guard let lastFrame else { return false }
        return lastFrame.status != .completed && lastFrame.status != .error
    }

    enum Quality {
        case moving, settled

        // Rotate the subpixel grid to give every sample a different x and y.
        // All samples belong to one pose. Moving edges never borrow history.
        var offsets: [SIMD2<Float>] {
            switch self {
            case .moving: [.zero]
            case .settled: [
                    [-0.4375, 0.0625], [-0.3125, -0.3125], [-0.1875, 0.4375], [-0.0625, -0.0625],
                    [0.0625, 0.3125], [0.1875, -0.4375], [0.3125, 0.1875], [0.4375, -0.1875]
                ]
            }
        }
    }
    private(set) var projection: StudioCamera?

    init(folder: URL) async throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue(),
              let rendered = gpu.makeEvent(), let resolved = gpu.makeEvent()
        else { throw StudioError.metalUnavailable }
        self.device = gpu
        self.queue = queue
        self.rendered = rendered
        self.resolved = resolved
        let source = try String(contentsOf: folder.appending(path: "Resolve.msl"), encoding: .utf8)
        let library = try await gpu.makeLibrary(source: source, options: nil)
        guard let resolve = library.makeFunction(name: "resolveStudio") else { throw StudioError.metalUnavailable }
        pipeline = try await gpu.makeComputePipelineState(function: resolve)
        wallpaper = try await MTKTextureLoader(device: gpu).newTexture(
            URL: folder.appending(path: "Aperture.png"),
            options: [.SRGB: true, .generateMipmaps: true, .origin: MTKTextureLoader.Origin.topLeft]
        )
        renderer = try RealityRenderer()
        model = try await StudioModel(folder: folder)
        renderer.cameraSettings.colorBackground = .color(CGColor(gray: 0, alpha: 0))
        renderer.cameraSettings.isToneMappingEnabled = false
        renderer.lighting.resource = model.environment
        renderer.lighting.intensityExponent = -0.9
        let softbox = DirectionalLight()
        softbox.light.intensity = 365
        // Shadow-map texels can exceed the height of the key lips. Use the
        // baked contact occlusion to avoid moving stripes on these surfaces.
        softbox.look(at: .zero, from: [-0.50, 0.87, 0.41], relativeTo: nil)
        renderer.entities.append(contentsOf: [camera, model.body, softbox])
        renderer.activeCamera = camera
    }

    enum StudioError: Error { case metalUnavailable, renderTargetUnavailable }

    /// Oversample small previews without returning to a full 2x backing
    /// surface on a large Retina window. Never undersample the drawable.
    static func rasterSize(width: Int, height: Int) -> SIMD2<Int> {
        let scale = min(1.5, max(1.0, sqrt(1_600_000 / Double(width * height))))
        return [Int((Double(width) * scale).rounded()), Int((Double(height) * scale).rounded())]
    }

    /// Reuse one scene buffer at both quality levels. Only the last
    /// sample is presented, so intermediate poses never flicker.
    @discardableResult
    func draw(pose: StudioPose, quality: Quality = .settled, into output: MTLTexture,
              present drawable: CAMetalDrawable? = nil) throws -> MTLCommandBuffer {
        let width = output.width, height = output.height
        let raster = Self.rasterSize(width: width, height: height)
        if canvas?.width != raster.x || canvas?.height != raster.y ||
            accumulation?.width != width || accumulation?.height != height {
            let info = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                                                                width: raster.x, height: raster.y, mipmapped: false)
            info.usage = [.renderTarget, .shaderRead, .shaderWrite]
            info.storageMode = .private
            canvas = device.makeTexture(descriptor: info)
            info.width = width
            info.height = height
            info.usage = [.shaderRead, .shaderWrite]
            accumulation = device.makeTexture(descriptor: info)
        }
        guard let canvas else { throw StudioError.renderTargetUnavailable }
        let view = StudioCamera(pose: pose, aspect: Float(width) / Float(height))
        model.updateLegends(intensity: pose.intensity.y)
        model.body.orientation = view.yaw
        model.hinge.orientation = view.hinge
        camera.orientation = view.orientation
        camera.components.set(PerspectiveCameraComponent(near: 0.5, far: 2, fieldOfViewInDegrees: view.fieldOfView,
                                                          fieldOfViewOrientation: .vertical))
        let target = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: canvas))
        let samples = quality.offsets
        let panel = view.panelProjection(center: model.panelBounds.center, output: [width, height], raster: raster)
        let emission = pose.intensity.x * (1 - StudioModel.glassOpacity)
        for (index, offset) in samples.enumerated() {
            camera.position = view.samplePosition(offset, height: height)
            let parameters = SIMD4<Float>(Float(index), Float(samples.count), pose.values.w, emission)
            try submit(target, into: output, parameters: parameters, panel: panel,
                       present: index + 1 == samples.count ? drawable : nil)
        }
        projection = view
        guard let lastFrame else { throw StudioError.renderTargetUnavailable }
        return lastFrame
    }

    /// Fence RealityKit's queue and the resolve queue in both directions.
    /// No CPU wait on the display link or gesture delivery path.
    private func submit(_ target: RealityRenderer.CameraOutput, into output: MTLTexture,
                        parameters: SIMD4<Float>, panel: simd_float3x3, present drawable: CAMetalDrawable?) throws {
        guard let canvas, let accumulation, let command = queue.makeCommandBuffer()
        else { throw StudioError.renderTargetUnavailable }
        var params = parameters
        var projection = panel
        let next = frame + 1
        command.encodeWaitForEvent(rendered, value: next)
        guard let encoder = command.makeComputeCommandEncoder() else { throw StudioError.renderTargetUnavailable }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(canvas, index: 0)
        encoder.setTexture(output, index: 1)
        encoder.setTexture(accumulation, index: 2)
        encoder.setTexture(wallpaper, index: 3)
        encoder.setBytes(&params, length: MemoryLayout.size(ofValue: params), index: 0)
        encoder.setBytes(&projection, length: MemoryLayout.size(ofValue: projection), index: 1)
        encoder.dispatchThreads(.init(width: output.width, height: output.height, depth: 1),
                                threadsPerThreadgroup: .init(width: 16, height: 16, depth: 1))
        encoder.endEncoding()
        command.encodeSignalEvent(resolved, value: next)
        try renderer.updateAndRender(deltaTime: 1.0 / 60.0, cameraOutput: target,
                                     actionsBeforeRender: frame == 0 ? [] : [.wait(for: resolved, value: frame)],
                                     actionsAfterRender: [.signal(rendered, value: next)])
        if let drawable { command.present(drawable) }
        command.commit()
        frame = next
        lastFrame = command
    }
}
