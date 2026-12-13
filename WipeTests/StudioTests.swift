import Metal
import RealityKit
import Testing
@testable import Wipe

@MainActor
struct StudioTests {
    @Test func projectionPicksVisibleSurfaces() {
        let hero = StudioCamera(pose: .init(.both), aspect: 1.7)
        #expect(hero.select(at: [0.5, 0.64]) == .screen)
        #expect(hero.select(at: [0.5, 0.30]) == .keyboard)
        #expect(hero.select(at: [0.5, 0.17]) == .both)
        #expect(hero.select(at: [0.01, 0.99]) == nil)
        for aspect: Float in [0.93, 1.7, 3.15] {
            for mode in [CleaningMode.keyboard, .screen] {
                let view = StudioCamera(pose: .init(mode), aspect: aspect)
                #expect(view.select(at: [0.5, 0.5]) == mode)
            }
        }
    }

    @Test func exportedMeshKeepsMillimetresAndPortOrientation() async throws {
        guard #available(macOS 15, *) else { return }
        let url = try #require(Bundle.main.resourceURL).appending(path: "Studio/MacBookPro14.usdz")
        let model = try await Entity(contentsOf: url)
        let bounds = model.visualBounds(relativeTo: nil)
        #expect(abs(bounds.extents.x - 0.3108) < 0.0001)
        #expect(abs(bounds.extents.z - 0.2163) < 0.0001)
        #expect(abs(bounds.min.y + 0.0113) < 0.0001)
        let ports = try #require(model.findEntity(named: "Socket")).visualBounds(relativeTo: nil)
        #expect(ports.max.y < 0 && ports.min.y > -0.01)
        #expect(ports.extents.x > 0.309)
        // The polished finish must span the actual shoulder, not just the port trim.
        let chamfer = try #require(model.findEntity(named: "DiamondCut")).visualBounds(relativeTo: nil)
        #expect(chamfer.extents.x > 0.309 && chamfer.extents.z > 0.215)
        let panel = try #require(model.findEntity(named: "LidOLED")).visualBounds(relativeTo: nil)
        #expect(abs(panel.extents.x / panel.extents.y - 3024.0 / 1986) < 0.001)
        let glass = try #require(model.findEntity(named: "LidGlass")).visualBounds(relativeTo: nil)
        #expect(glass.min.z > panel.max.z)
        let shell = try #require(model.findEntity(named: "LidAlloy")).visualBounds(relativeTo: nil)
        let seal = try #require(model.findEntity(named: "LidSeal")).visualBounds(relativeTo: nil)
        let clutch = try #require(model.findEntity(named: "Hinge")).visualBounds(relativeTo: nil)
        #expect(clutch.max.y > 0 && clutch.max.y < shell.min.y)
        #expect(abs(shell.max.z - seal.min.z) < 0.000001)
        #expect(abs(seal.max.z - glass.max.z) < 0.000001)
        #expect(shell.extents.x > seal.extents.x && seal.extents.x > glass.extents.x)
        let island = try #require(model.findEntity(named: "LidIsland")).visualBounds(relativeTo: nil)
        let bezel = try #require(model.findEntity(named: "LidBezel")).visualBounds(relativeTo: nil)
        let lens = try #require(model.findEntity(named: "LidLens")).visualBounds(relativeTo: nil)
        #expect(abs(island.center.x) < 0.00001)
        #expect(panel.max.y - island.max.y > 0.0015)
        #expect(island.extents.x / island.extents.y > 2.0)
        for inlay in [island, bezel, lens] {
            #expect(abs(inlay.max.z - panel.max.z) < 0.000001)
            #expect(abs(inlay.min.z - panel.min.z) < 0.000001)
        }
    }

    @Test func metalPreviewRendersAndResizesWithTransparentEdges() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let renderer = try await StudioRenderer(folder: folder)
        for (index, mode) in CleaningMode.allCases.enumerated() {
            let width = 352 + index * 11, height = 222
            let info = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                width: width, height: height, mipmapped: false)
            info.storageMode = .shared
            info.usage = [.shaderWrite, .shaderRead]
            let texture = try #require(renderer.device.makeTexture(descriptor: info))
            let command = try renderer.draw(pose: .init(mode), into: texture)
            checkCompletion(command)
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            #expect(bytes[3] == 0)
            #expect(bytes[(height / 2 * width + width / 2) * 4 + 3] == 255)
            // Catch missing lighting, a solid-white emission layer and a missing wallpaper.
            let blue = stride(from: 0, to: bytes.count, by: 4).count {
                Int(bytes[$0]) - Int(bytes[$0 + 2]) > 18 && bytes[$0 + 3] == 255
            }
            #expect(blue > 200)
        }
    }

    @Test func oversamplingPreservesNativeResolutionAndCapsExtraWork() {
        guard #available(macOS 15, *) else { return }
        #expect(StudioRenderer.rasterSize(width: 928, height: 548) == SIMD2(1392, 822))
        let large = StudioRenderer.rasterSize(width: 1448, height: 910)
        #expect(large.x >= 1448 && large.y >= 910)
        #expect(large.x * large.y < 1_603_000)
        #expect(StudioRenderer.rasterSize(width: 1700, height: 1280) == SIMD2(1700, 1280))
        let grid = StudioRenderer.Quality.settled.offsets
        #expect(Set(grid.map(\.x)).count == 8)
        #expect(Set(grid.map(\.y)).count == 8)
        #expect(grid.reduce(SIMD2<Float>.zero, +) == .zero)
    }

    @Test func spaceBlackLidHasSmoothCoverageWhileMovingAndAtRest() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let renderer = try await StudioRenderer(folder: folder)
        let w = 928, h = 548
        let info = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                            width: w, height: h, mipmapped: false)
        info.storageMode = .shared
        info.usage = [.shaderRead, .shaderWrite]
        let output = try #require(renderer.device.makeTexture(descriptor: info))
        for quality in [StudioRenderer.Quality.moving, .settled] {
            checkCompletion(try renderer.draw(pose: .init(.both), quality: quality, into: output))
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
            output.getBytes(&pixels, bytesPerRow: 4 * w, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            // Check the diagonal top edge, well above the floor shadow.
            let covered = (245..<465).count { x in
                (20..<90).contains { y in
                    let alpha = pixels[4 * (y * w + x) + 3]
                    return alpha > 5 && alpha < 250
                }
            }
            #expect(covered > 175)
            // Compare the softbox reflection across the palm rests, and
            // separate the fine metal relief from the smoother trackpad.
            func patch(_ cx: Int, _ cy: Int) -> (tone: Double, detail: Double) {
                var sum = 0.0, energy = 0.0
                func green(_ x: Int, _ y: Int) -> Double { Double(pixels[4 * (y * w + x) + 1]) }
                for y in (cy - 6)..<(cy + 6) {
                    for x in (cx - 6)..<(cx + 6) {
                        let mean = (green(x-1, y) + green(x+1, y) + green(x, y-1) + green(x, y+1)) / 4
                        let delta = green(x, y) - mean
                        sum += green(x, y)
                        energy += delta * delta
                    }
                }
                return (sum / 144, (energy / 144).squareRoot())
            }
            let left = patch(365, 450), right = patch(629, 389), glass = patch(501, 426)
            #expect(pixels[4 * (430 * w + 395) + 3] == 255)
            #expect(left.tone < 125 && right.tone > 30)
            #expect(left.tone - right.tone > 16)
            #expect(left.detail > glass.detail + 0.2 && left.detail < 2.5)
        }
    }

    @Test func screenRimStaysStraightAndEvenAtDifferentPixelAlignments() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let renderer = try await StudioRenderer(folder: folder)
        for (w, h) in [(928, 548), (1003, 607), (1448, 976)] {
            let info = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                width: w, height: h, mipmapped: false)
            info.storageMode = .shared
            info.usage = [.shaderRead, .shaderWrite]
            let output = try #require(renderer.device.makeTexture(descriptor: info))
            var pixels = [SIMD4<UInt8>](repeating: .zero, count: w * h)
            for quality in [StudioRenderer.Quality.moving, .settled] {
                checkCompletion(try renderer.draw(pose: .init(.screen), quality: quality, into: output))
                output.getBytes(&pixels, bytesPerRow: 4 * w, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
                // Locate the silhouette by coverage, independent of the window background.
                let left = try #require((0..<w).first { pixels[h / 2 * w + $0].w >= 128 })
                let right = try #require((0..<w).last { pixels[h / 2 * w + $0].w >= 128 })
                let top = try #require((0..<h).first { pixels[$0 * w + w / 2].w >= 128 })
                let height = Int((Double(right - left + 1) * 212.5 / 310.8).rounded())
                let bottom = top + height
                try #require(left > 0 && right < w - 1 && height > 100 && bottom < h)
                // Exclude rounded corners. Check both coverage and the narrow reflection.
                let rows = (top + height / 8)..<(bottom - height / 8)
                let columns = (w / 3)..<(2 * w / 3)
                let edges = [rows.map { pixels[$0 * w + left] }, rows.map { pixels[$0 * w + right] },
                             columns.map { pixels[top * w + $0] }]
                for edge in edges {
                    let coverage = edge.map(\.w)
                    let green = edge.map(\.y)
                    #expect(coverage.max()! - coverage.min()! <= 3)
                    #expect(green.max()! - green.min()! <= 6)
                }
                // Trace the first transition out of the black bezel across both
                // ends of the clutch and the exposed rim. Skip only the corners.
                let pixelsPerMM = Double(right - left + 1) / 310.8
                let inset = Int((15 * pixelsPerMM).rounded())
                let span = (left + inset)..<(right - inset)
                let band = (bottom - Int(6 * pixelsPerMM))...bottom
                let edgeRows = span.compactMap { x in
                    band.first { y in pixels[y * w + x].y >= 18 }
                }
                #expect(edgeRows.count == span.count)
                let first = try #require(edgeRows.min())
                let last = try #require(edgeRows.max())
                #expect(last - first <= 1)
                #expect(span.allSatisfy { pixels[last * w + $0].y < 45 })

                // On the uniform lavender band, at most one row should mix
                // light from the last OLED pixels into the black matrix.
                let probe = left + (right - left) * 28 / 100
                let oledBottom = bottom - Int((9.7 * pixelsPerMM).rounded())
                let samples = ((oledBottom - 4)...(oledBottom + 4)).map { pixels[$0 * w + probe].y }
                #expect(samples[0] > 85 && samples[8] < 12)
                #expect(samples.count { $0 > 12 && Int($0) + 5 < Int(samples[0]) } <= 1)
            }
        }
    }

    private let referenceWidth = 1448

    @available(macOS 15, *)
    private func referencePixels(_ renderer: StudioRenderer, pose: StudioPose,
                                 quality: StudioRenderer.Quality = .settled) throws -> [SIMD4<UInt8>] {
        let w = referenceWidth, h = 976
        let info = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                            width: w, height: h, mipmapped: false)
        info.storageMode = .shared
        info.usage = [.shaderRead, .shaderWrite]
        let output = try #require(renderer.device.makeTexture(descriptor: info))
        var pixels = [SIMD4<UInt8>](repeating: .zero, count: w * h)
        checkCompletion(try renderer.draw(pose: pose, quality: quality, into: output))
        output.getBytes(&pixels, bytesPerRow: 4 * w, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return pixels
    }

    @Test func obliquePanelHasOneTransitionDuringMotionAndAtRest() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let renderer = try await StudioRenderer(folder: folder)
        for quality in [StudioRenderer.Quality.moving, .settled] {
            let pixels = try referencePixels(renderer, pose: .init(.both), quality: quality)
            // Trace a quiet section of the lavender ribbon in the default
            // perspective. A diagonal may graze a second pixel near a corner.
            var wide = 0
            for x in 472..<516 {
                let values = (594...612).map { Int(pixels[$0 * referenceWidth + x].y) }
                let top = values[0], bottom = values[values.count - 1]
                try #require(top - bottom > 60)
                let mixed = values.count { $0 > bottom + 5 && $0 < top - 5 }
                if mixed > 1 { wide += 1 }
            }
            #expect(wide <= 5)
        }
    }

    @Test func darkHardwareRetainsContrastWithoutBrightTrim() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let renderer = try await StudioRenderer(folder: folder)
        var pixels = try referencePixels(renderer, pose: .init(.keyboard))
        func green(_ x: Int, _ y: Int) -> Int { Int(pixels[y * referenceWidth + x].y) }

        let sensor = (418...430).flatMap { y in (1050...1062).map { green($0, y) } }.sorted()
        #expect((20...40).contains(sensor[sensor.count / 2]))
        #expect(sensor.last! < 50)

        pixels = try referencePixels(renderer, pose: .init(.both))
        let palm = green(1044, 747)
        let peak = (749...755).map { green(1044, $0) }.max()!
        #expect(peak >= palm && peak - palm < 20)

        var side = StudioPose(.both)
        side.values = [12, -60, -9, 1]
        pixels = try referencePixels(renderer, pose: side)
        // The rolled vent is recessed, and the SD slot has no external pins.
        let vent = (859...863).map { green(808, $0) }
        #expect(vent.min()! + 15 < green(808, 855))
        let gold = (797..<832).contains { y in
            (959..<1030).contains { x in
                let bgra = pixels[y * referenceWidth + x]
                return bgra.z > 60 && Int(bgra.z) - Int(bgra.x) > 10
            }
        }
        #expect(!gold)
    }

    @Test func keycapsAndWellShareBlackFinish() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let model = try await StudioModel(folder: folder)
        func material(_ name: String) throws -> PhysicallyBasedMaterial {
            let part = try #require(model.body.findEntity(named: name))
            let mesh = try #require(part.components[ModelComponent.self])
            return try #require(mesh.materials.first as? PhysicallyBasedMaterial)
        }
        let well = try material("KeyWell")
        let keys = try material("Keycaps")
        #expect(keys.baseColor.tint == well.baseColor.tint)
        #expect(keys.specular.scale == well.specular.scale)
        #expect(keys.emissiveColor.texture != nil && well.emissiveColor.texture == nil)
        #expect(well.ambientOcclusion.texture != nil)
    }

    @Test func transitionsStartAndStopGently() {
        let start = StudioPose(.screen)
        let end = StudioPose(.keyboard)
        #expect(start.interpolated(to: end, progress: -1) == start)
        #expect(start.interpolated(to: end, progress: 1.1) == end)
        let early = start.interpolated(to: end, progress: 0.05)
        let late = start.interpolated(to: end, progress: 0.95)
        #expect(abs(early.values.x - start.values.x) < 0.6)
        #expect(abs(late.values.x - end.values.x) < 0.6)
        #expect(early.intensity.x > late.intensity.x)
        #expect(early.intensity.y < late.intensity.y)
    }

    @Test func interruptedZoomPicksUpPositionAndVelocityWithoutOvershoot() {
        let rest = StudioPose(.screen)
        var middle = rest, close = rest
        middle.values.w = 1.5
        close.values.w = 2.5
        let first = StudioTransition(from: rest, to: middle, kind: .zoom, at: 0)
        let time = first.duration / 2
        let next = StudioTransition(from: rest, to: close, kind: .zoom, at: time, interrupting: first)
        let current = first.pose(at: time)
        #expect(next.pose(at: time) == current)
        let incoming = current.values.w - first.pose(at: time - 0.001).values.w
        let outgoing = next.pose(at: time + 0.001).values.w - current.values.w
        #expect(abs(incoming - outgoing) < 0.0001)
        #expect(next.pose(at: time + next.duration) == close)
        let reverse = StudioTransition(from: rest, to: rest, kind: .zoom, at: time, interrupting: first)
        var last = current.values.w
        for frame in 1...20 {
            let zoom = reverse.pose(at: time + reverse.duration * Double(frame) / 20).values.w
            #expect(zoom >= 1 && zoom <= last)
            last = zoom
        }
        #expect(last == 1)
    }

    @Test func previewZoomIsAbsoluteAndSilentDuringConfiguration() {
        let input = PreviewInteraction()
        var frames = 0
        var callbacks = 0
        input.onChange = { _ in frames += 1 }
        input.onZoomChange = { _ in callbacks += 1 }
        input.configure(mode: .screen, locked: false, reduceMotion: true, rest: .init(.screen))
        input.setZoom(1.75)
        input.setZoom(1.75)
        input.setZoom(.nan)
        #expect(frames == 2)
        #expect(input.pose.values.w == 1.75)
        input.setZoom(4)
        #expect(input.pose.values.w == 2.5)
        input.configure(mode: .both, locked: false, reduceMotion: true, rest: .init(.both))
        #expect(input.pose == StudioPose(.both))
        let locked = StudioPose(.both, locked: true)
        input.configure(mode: .both, locked: true, reduceMotion: false, rest: locked)
        input.setZoom(2)
        #expect(input.pose == locked)
        #expect(!input.isAnimating)
        #expect(callbacks == 0)
    }

    @Test func zoomHasTransparentEdgesAndAnOpaqueCentre() async throws {
        guard #available(macOS 15, *), MTLCreateSystemDefaultDevice() != nil else { return }
        let folder = try #require(Bundle.main.resourceURL).appending(path: "Studio")
        let renderer = try await StudioRenderer(folder: folder)
        let w = 480, h = 286
        let info = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        info.storageMode = .shared
        info.usage = [.shaderRead, .shaderWrite]
        let output = try #require(renderer.device.makeTexture(descriptor: info))
        var pose = StudioPose(.both)
        pose.values.w = 1.43
        for quality in [StudioRenderer.Quality.moving, .settled] {
            checkCompletion(try renderer.draw(pose: pose, quality: quality, into: output))
            #expect(!renderer.isBusy)
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            output.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            func peakAlpha(_ row: Int) -> UInt8 {
                (0..<w).map { bytes[4 * (row * w + $0) + 3] }.max() ?? 0
            }
            #expect(peakAlpha(0) == 0)
            #expect(peakAlpha(h - 1) == 0)
            #expect(peakAlpha(h - 9) < peakAlpha(h - 27))
            #expect((80...180).contains(Int(peakAlpha(h - 27))))
            #expect(peakAlpha(h / 2) == 255)
        }
    }

    private func checkCompletion(_ buffer: MTLCommandBuffer) {
        buffer.waitUntilCompleted()
        #expect(buffer.status == .completed)
    }
}
