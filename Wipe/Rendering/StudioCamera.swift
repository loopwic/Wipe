import Foundation
import simd

/// Angles are in degrees. The fourth component is the optical magnification.
struct StudioPose: Equatable {
    var values: SIMD4<Float>

    // Light from the OLED and key legends fades as the camera moves.
    var intensity: SIMD2<Float>

    init(_ mode: CleaningMode, locked: Bool = false) {
        intensity = [locked ? 0.025 : (mode == .keyboard ? 0.23 : 1.1),
                     mode == .screen ? 0.22 : (mode == .keyboard ? 0.82 : 0.66)]
        values = switch mode {
        case .both: [20, 30, -11, 1]
        // Face the display squarely so both sides stay on the same pixel
        // columns along their entire length after the transition settles.
        case .screen: [5, 0, -5, 1]
        case .keyboard: [70, -9, 6, 1]
        }
    }

    func interpolated(to end: Self, progress: Float) -> Self {
        let t = min(1, max(0, progress))
        if t == 1 { return end }
        // Start and land at zero velocity, including the backlight changes.
        let mix = t * t * (3 - 2 * t)
        var pose = self
        pose.values = values + (end.values - values) * mix
        pose.intensity = intensity + (end.intensity - intensity) * mix
        return pose
    }

    func dragging(_ offset: CGPoint) -> Self {
        var next = self
        next.values.x = min(78, max(3, values.x + Float(offset.y) * 0.25))
        next.values.y = min(79, max(-79, values.y + Float(offset.x) * 0.38))
        return next
    }
}

/// Finite-duration camera move. Retarget each component from its position
/// and velocity at the time of the input, including between display ticks.
struct StudioTransition {
    enum Kind { case mode, recenter, zoom }

    let start: StudioPose
    let end: StudioPose
    let duration: TimeInterval
    private let began: TimeInterval
    private let tangent: SIMD4<Float>
    private let lightTangent: SIMD2<Float>

    init(from current: StudioPose, to target: StudioPose, kind: Kind, at time: TimeInterval,
         interrupting previous: Self? = nil) {
        start = previous?.pose(at: time) ?? current
        end = target
        began = time
        let delta = end.values - start.values
        let angle = Double(max(abs(delta.x), abs(delta.y)))
        let travel = min(1, max(angle / 65, Double(abs(delta.w)) / 1.5))
        duration = switch kind {
        case .mode: 0.24 + 0.16 * travel
        case .recenter: 0.17 + 0.15 * travel
        case .zoom: 0.14 + 0.10 * travel
        }
        guard let previous else {
            tangent = .zero
            lightTangent = .zero
            return
        }
        // Derivative of the previous cubic, scaled to the new duration.
        // Clamp the tangents to keep zoom, light and angles monotone.
        let t = previous.progress(at: time)
        let scale = Float(duration / previous.duration)
        let speed = 6 * t * (1 - t) * scale
        let carry = (1 - t) * (1 - 3 * t) * scale
        let motion = (previous.end.values - previous.start.values) * speed + previous.tangent * carry
        let light = (previous.end.intensity - previous.start.intensity) * speed + previous.lightTangent * carry
        let lightDelta = end.intensity - start.intensity
        tangent = simd_clamp(motion, simd_min(.zero, 3 * delta), simd_max(.zero, 3 * delta))
        lightTangent = simd_clamp(light, simd_min(.zero, 3 * lightDelta), simd_max(.zero, 3 * lightDelta))
    }

    private func progress(at time: TimeInterval) -> Float {
        min(1, max(0, Float((time - began) / duration)))
    }

    func pose(at time: TimeInterval) -> StudioPose {
        let t = progress(at: time)
        guard t < 1 else { return end }
        var result = start.interpolated(to: end, progress: t)
        let weight = t * (1 - t) * (1 - t)
        result.values += tangent * weight
        result.intensity += lightTangent * weight
        return result
    }
}

/// Use the same pinhole projection to frame both halves and pick them with
/// the mouse. The exported Blender asset is Y-up, in metres, facing +Z.
struct StudioCamera {
    static let pivot: SIMD3<Float> = [0, 0.0005, -0.1044]
    private static let distance: Float = 1.12
    let yaw: simd_quatf
    let hinge: simd_quatf
    let orientation: simd_quatf
    let position: SIMD3<Float>
    let fieldOfView: Float
    private let viewport: SIMD2<Float>

    init(pose: StudioPose, aspect: Float) {
        let rad = pose.values * (.pi / 180)
        let turn = simd_quatf(angle: rad.y, axis: [0, 1, 0])
        let tilt = simd_quatf(angle: -rad.x, axis: [1, 0, 0])
        let lid = simd_quatf(angle: rad.z, axis: [1, 0, 0])
        yaw = turn
        orientation = tilt
        hinge = lid
        var corners = [SIMD3<Float>]()
        for x: Float in [-0.1554, 0.1554] {
            for z: Float in [-0.10815, 0.10815] {
                corners.append([x, -0.0113, z])
                corners.append([x, 0, z])
            }
            corners.append(Self.pivot + lid.act([x, 0.2125, -0.0015]))
        }
        let view = tilt.inverse * turn
        let points = corners.map { view.act($0) }
        var center = SIMD2<Float>.zero
        var span = SIMD2<Float>.zero
        let d = Self.distance
        // Perspective changes the projected centre as the camera translates.
        for _ in 0..<4 {
            var low = SIMD2<Float>(repeating: .infinity)
            var high = -low
            for p in points {
                let xy = (SIMD2(p.x, p.y) - center) * (d / (d - p.z))
                low = simd_min(low, xy)
                high = simd_max(high, xy)
            }
            center += (low + high) * 0.5
            span = high - low
        }
        position = tilt.act([center.x, center.y, d])
        let h = max(span.y, span.x / aspect) * 1.125 / pose.values.w
        viewport = [h * aspect, h]
        fieldOfView = atan(h / (2 * d)) * (360 / .pi)
    }

    /// Subpixel shift at the model plane, in camera space. The logical
    /// camera stays centred for picking and for the next interaction.
    func samplePosition(_ offset: SIMD2<Float>, height: Int) -> SIMD3<Float> {
        let xy = offset * (viewport.y / Float(height))
        return position + orientation.act([xy.x, xy.y, 0])
    }

    /// Invert the plane-to-pixel projection once per pose. The result maps
    /// centred drawable pixels to homogeneous millimetres on the OLED.
    func panelProjection(center: SIMD3<Float>, output: SIMD2<Int>, raster: SIMD2<Int>) -> simd_float3x3 {
        let rotation = orientation.inverse * yaw * hinge
        let origin = orientation.inverse.act(yaw.act(Self.pivot + hinge.act(center - Self.pivot)) - position)
        guard simd_dot(rotation.act([0, 0, 1]), -origin) > 0.0001 else {
            return simd_float3x3(diagonal: .zero)
        }
        let fy = Float(output.y) * Self.distance / viewport.y
        let fx = fy * Float(output.x * raster.y) / Float(output.y * raster.x)
        func project(_ v: SIMD3<Float>) -> SIMD3<Float> {
            [v.x * fx, -v.y * fy, -v.z]
        }
        return simd_float3x3(columns: (project(rotation.act([0.001, 0, 0])),
                                       project(rotation.act([0, 0.001, 0])),
                                       project(origin))).inverse
    }

    /// Normalized AppKit coordinates, origin at the lower left.
    func select(at point: SIMD2<Float>) -> CleaningMode? {
        let xy = (point - 0.5) * viewport
        let origin = yaw.inverse.act(position)
        let ray = yaw.inverse.act(orientation.act([xy.x, xy.y, -Self.distance]))
        let deck = origin - ray * (origin.y / ray.y)
        if abs(deck.x) <= 0.1554, abs(deck.z) <= 0.10815 {
            return abs(deck.x) < 0.1397 && abs(deck.z + 0.0349) < 0.05734 ? .keyboard : .both
        }
        let eye = hinge.inverse.act(origin - Self.pivot)
        let direction = hinge.inverse.act(ray)
        let screen = eye + direction * ((0.00219 - eye.z) / direction.z)
        if abs(screen.x) <= 0.1554, (0...0.2125).contains(screen.y) { return .screen }
        return nil
    }
}
