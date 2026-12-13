import SceneKit
import AppKit

/// Compatibility renderer for macOS 14 or a failed GPU setup.
final class LegacyPreview: SCNView, PreviewSurface {
    private let laptop = MacBook()
    private let feather = CAGradientLayer()
    private let pitch = SCNNode()
    private let lens = SCNCamera()
    private let cameraNode = SCNNode()
    private let interaction = PreviewInteraction()
    private var link: CADisplayLink?
    private var aspect: CGFloat = 1.7
    var onSelect: ((CleaningMode) -> Void)?
    var onZoomChange: ((CGFloat) -> Void)? {
        didSet { interaction.onZoomChange = onZoomChange }
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 464, height: 280), options: nil)
        let scene = SCNScene()
        scene.rootNode.addChildNode(pitch)
        pitch.addChildNode(laptop.body)
        lens.zNear = 40
        lens.zFar = 160
        lens.projectionDirection = .vertical
        cameraNode.camera = lens
        scene.rootNode.addChildNode(cameraNode)

        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, _ color: UInt32, _ angles: SCNVector3) {
            let node = SCNNode()
            let light = SCNLight()
            light.type = type
            light.intensity = intensity
            light.color = NSColor(rgb: color)
            node.light = light
            node.eulerAngles = angles
            scene.rootNode.addChildNode(node)
        }
        light(.ambient, 340, 0xd8deff, SCNVector3Zero)
        light(.directional, 860, 0xfff9f4, SCNVector3(-0.9, -0.75, 0))
        light(.directional, 460, 0xd7ddff, SCNVector3(-0.3, 1.23, 0))
        light(.directional, 780, 0xeceaff, SCNVector3(-0.8, 2.65, 0))
        self.scene = scene
        pointOfView = cameraNode
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        wantsLayer = true
        feather.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        layer?.mask = feather
        rendersContinuously = false
        interaction.install(on: self)
        interaction.onChange = { [weak self] _ in self?.refresh() }
        interaction.onTap = { [weak self] point in self?.select(at: point) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(mode: CleaningMode, locked: Bool, reduceMotion: Bool) {
        var rest = StudioPose(mode, locked: locked)
        rest.values = switch mode {
        case .keyboard: [53, -15, -1, 1]
        case .screen: [6, 0, -6, 1]
        case .both: [23, 25, -12, 1]
        }
        let animate = interaction.mode != nil && mode != interaction.mode && !locked && !reduceMotion
        guard interaction.configure(mode: mode, locked: locked, reduceMotion: reduceMotion, rest: rest) else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animate ? 0.18 : 0
        laptop.highlight(mode: mode, locked: locked)
        SCNTransaction.commit()
    }

    func setZoom(_ value: CGFloat) { interaction.setZoom(value) }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
    }

    override func layout() {
        super.layout()
        guard bounds.height > 0, bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        feather.frame = bounds
        CATransaction.commit()
        let ratio = bounds.width / bounds.height
        if abs(ratio - aspect) > 0.001 {
            aspect = ratio
            applyPose()
        }
    }

    /// A finite display link keeps SceneKit's camera and the edge fade in
    /// phase. No implicit transform animation is left running during drags.
    private func refresh() {
        if interaction.isAnimating, window != nil {
            guard link == nil else { return }
            let clock = displayLink(target: self, selector: #selector(advance))
            clock.preferredFrameRateRange = .init(minimum: 30, maximum: 60, preferred: 60)
            link = clock
            clock.add(to: .main, forMode: .common)
        } else {
            link?.invalidate()
            link = nil
            applyPose()
        }
    }

    @objc private func advance() {
        interaction.advance()
        if interaction.isAnimating { applyPose() } else { refresh() }
    }

    private func applyPose() {
        guard interaction.mode != nil else { return }
        let values = interaction.pose.values
        let angle = CGFloat(values.x) * .pi / 180
        let turn = CGFloat(values.y) * .pi / 180
        let lid = CGFloat(values.z) * .pi / 180
        let zoom = CGFloat(values.w)
        let width = 0.025 + 0.165 * min(1, (zoom - 1) / 0.22)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        feather.locations = [0, NSNumber(value: Double(width)), NSNumber(value: Double(1 - width)), 1]
        CATransaction.commit()
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        pitch.eulerAngles.x = angle
        laptop.body.eulerAngles.y = turn
        laptop.hinge.eulerAngles.x = lid
        frameModel(pitch: angle, turn: turn, lid: lid, zoom: zoom)
        SCNTransaction.commit()
    }

    /// Project the corners of both halves before fitting the lens. Keep the
    /// whole device in frame even when the user rotates it in a narrow window.
    private func frameModel(pitch: CGFloat, turn: CGFloat, lid: CGFloat, zoom: CGFloat) {
        let distance: CGFloat = 95
        let halfDepth = Unibody.depth / 2
        let bottom = -(Unibody.height - 0.37)
        let edges: [(CGFloat, CGFloat)] = [
            (bottom, halfDepth), (bottom, -halfDepth), (0, halfDepth), (0, -halfDepth),
            (Unibody.lidLength * cos(lid), -Unibody.hingeY + Unibody.lidLength * sin(lid))
        ]
        var bounds = CGRect.null
        for x: CGFloat in [-Unibody.width / 2, Unibody.width / 2] {
            for (y, z) in edges {
                let side = cos(turn) * x + sin(turn) * z
                let depth = cos(turn) * z - sin(turn) * x
                let up = cos(pitch) * y - sin(pitch) * depth
                let forward = sin(pitch) * y + cos(pitch) * depth
                let scale = distance / (distance - forward)
                bounds = bounds.union(CGRect(x: side * scale, y: up * scale, width: 0, height: 0))
            }
        }
        let height = max(bounds.height, bounds.width / aspect) * 1.14 / zoom
        lens.fieldOfView = 360 / .pi * atan(height / (2 * distance))
        cameraNode.position = SCNVector3(bounds.midX, bounds.midY, distance)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: interaction.cursor)
    }

    private func select(at point: CGPoint) {
        guard let first = hitTest(point, options: [:]).first, first.node.castsShadow else { return }
        var node: SCNNode? = first.node
        while let current = node {
            if current.name == "keyboard" { onSelect?(.keyboard); return }
            if current.name == "display" { onSelect?(.screen); return }
            node = current.parent
        }
        onSelect?(.both)
    }
}
