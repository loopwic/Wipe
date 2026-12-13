import AppKit
import Metal
import QuartzCore
import simd

/// Both renderers use the same gesture arbitration and camera motion. The
/// renderer owns the display link and asks for a pose only when drawing.
final class PreviewInteraction: NSObject, NSGestureRecognizerDelegate {
    private weak var view: NSView?
    private var locked = false
    private var reduceMotion = false
    private var target = StudioPose(.both)
    private var transition: StudioTransition?
    private var dragStart: StudioPose?
    private var pinchStart: Float?
    private(set) var mode: CleaningMode?
    private(set) var pose = StudioPose(.both)
    var onChange: ((_ moving: Bool) -> Void)?
    var onTap: ((CGPoint) -> Void)?
    var onZoomChange: ((CGFloat) -> Void)?
    var isAnimating: Bool { transition != nil }
    var cursor: NSCursor { locked ? .arrow : (dragStart == nil ? .openHand : .closedHand) }

    func install(on view: NSView) {
        self.view = view
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = self
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(NSPanGestureRecognizer(target: self, action: #selector(rotateModel)))
        view.addGestureRecognizer(NSMagnificationGestureRecognizer(target: self, action: #selector(magnifyModel)))
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                           shouldRequireFailureOf otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        otherGestureRecognizer.target === self && otherGestureRecognizer is NSPanGestureRecognizer
    }

    @discardableResult
    func configure(mode: CleaningMode, locked: Bool, reduceMotion: Bool, rest: StudioPose) -> Bool {
        self.reduceMotion = reduceMotion
        guard mode != self.mode || locked != self.locked else {
            if reduceMotion, isAnimating { move(.mode) }
            return false
        }
        let first = self.mode == nil
        self.mode = mode
        self.locked = locked
        target = rest
        dragStart = nil
        pinchStart = nil
        for gesture in view?.gestureRecognizers ?? [] where gesture.target === self {
            gesture.isEnabled = !locked
        }
        refreshCursor()
        move(.mode, immediate: first || locked)
        return true
    }

    private func limitedZoom(_ value: CGFloat) -> Float {
        Float(min(PreviewZoom.range.upperBound, max(PreviewZoom.range.lowerBound, value)))
    }

    /// Absolute zoom from a control. Only gestures write back to SwiftUI.
    func setZoom(_ value: CGFloat) {
        guard !locked, mode != nil, value.isFinite else { return }
        let zoom = limitedZoom(value)
        guard zoom != target.values.w else { return }
        target.values.w = zoom
        pinchStart = nil
        if dragStart != nil {
            dragStart = nil
            refreshCursor()
        }
        move(.zoom)
    }

    private func move(_ kind: StudioTransition.Kind, immediate: Bool = false) {
        if !immediate, !reduceMotion, view?.window != nil {
            let next = StudioTransition(from: pose, to: target, kind: kind, at: CACurrentMediaTime(),
                                        interrupting: transition)
            pose = next.start
            transition = pose == target ? nil : next
        } else {
            transition = nil
            pose = target
        }
        onChange?(isAnimating)
    }

    func advance() {
        guard let transition else { return }
        pose = transition.pose(at: CACurrentMediaTime())
        if pose == target { self.transition = nil }
    }

    private func refreshCursor() {
        guard let view, let window = view.window else { return }
        window.invalidateCursorRects(for: view)
        if window.isKeyWindow, view.bounds.contains(view.convert(window.mouseLocationOutsideOfEventStream, from: nil)) {
            cursor.set()
        }
    }

    @objc private func rotateModel(_ pan: NSPanGestureRecognizer) {
        guard !locked, mode != nil else { return }
        if pan.state == .began {
            transition = nil
            dragStart = pose
            refreshCursor()
        }
        guard let dragStart else { return }
        if pan.state == .began || pan.state == .changed {
            let next = dragStart.dragging(pan.translation(in: view))
            guard next != pose else { return }
            pose = next
            onChange?(true)
        } else {
            self.dragStart = nil
            refreshCursor()
            move(.recenter)
        }
    }

    @objc private func magnifyModel(_ pinch: NSMagnificationGestureRecognizer) {
        guard !locked, mode != nil else { return }
        if pinch.state == .began {
            transition = nil
            pinchStart = pose.values.w
        }
        guard let pinchStart else { return }
        let zoom = pinch.state == .cancelled ? target.values.w : limitedZoom(CGFloat(pinchStart) * (1 + pinch.magnification))
        let changed = zoom != target.values.w
        if changed {
            target.values.w = zoom
            pose.values.w = zoom
            onZoomChange?(CGFloat(zoom))
        }
        if pinch.state == .began || pinch.state == .changed {
            if changed { onChange?(true) }
        } else {
            self.pinchStart = nil
            // A pinch may have intercepted a mode transition mid-rotation.
            move(.recenter)
        }
    }

    @objc private func tapped(_ tap: NSClickGestureRecognizer) {
        guard !locked, mode != nil, dragStart == nil, pinchStart == nil, let view, !view.bounds.isEmpty else { return }
        if target.values.w > 1 {
            setZoom(1)
            onZoomChange?(1)
        } else if pose.values.w == 1 {
            onTap?(tap.location(in: view))
        }
    }
}

@available(macOS 15, *)
final class MetalPreview: NSView, PreviewSurface {
    private let renderer: StudioRenderer
    private let canvas = CAMetalLayer()
    private let interaction = PreviewInteraction()
    private var link: CADisplayLink?
    private var refinement: Task<Void, Never>?
    private var requested: StudioRenderer.Quality?
    var onSelect: ((CleaningMode) -> Void)?
    var onFailure: ((Error) -> Void)?
    var onZoomChange: ((CGFloat) -> Void)? {
        didSet { interaction.onZoomChange = onZoomChange }
    }

    init(renderer: StudioRenderer) {
        self.renderer = renderer
        super.init(frame: .zero)
        wantsLayer = true
        canvas.device = renderer.device
        canvas.pixelFormat = .bgra8Unorm
        canvas.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        canvas.framebufferOnly = false
        canvas.isOpaque = false
        layer?.masksToBounds = true
        layer?.addSublayer(canvas)
        interaction.install(on: self)
        interaction.onChange = { [weak self] moving in self?.schedule(moving ? .moving : .settled) }
        interaction.onTap = { [weak self] point in self?.select(at: point) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        guard let window else {
            stopLink()
            return
        }
        center.addObserver(self, selector: #selector(visibilityChanged),
                           name: NSWindow.didChangeOcclusionStateNotification, object: window)
        resize(force: true)
    }

    @objc private func visibilityChanged() {
        if window?.occlusionState.contains(.visible) == true {
            if requested != nil || interaction.isAnimating { schedule(.settled) }
        } else {
            stopLink()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resize(force: true)
    }

    override func layout() {
        super.layout()
        resize(force: false)
    }

    private func resize(force: Bool) {
        guard let window, !bounds.isEmpty else { return }
        let pixels = convertToBacking(bounds).integral.size
        guard force || pixels != canvas.drawableSize || bounds != canvas.frame else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvas.frame = bounds
        canvas.contentsScale = window.backingScaleFactor
        canvas.drawableSize = pixels
        CATransaction.commit()
        schedule(inLiveResize ? .moving : .settled)
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        schedule(.settled)
    }

    func configure(mode: CleaningMode, locked: Bool, reduceMotion: Bool) {
        interaction.configure(mode: mode, locked: locked, reduceMotion: reduceMotion,
                              rest: StudioPose(mode, locked: locked))
    }

    func setZoom(_ value: CGFloat) { interaction.setZoom(value) }

    /// Input can arrive substantially faster than the display. Remember the
    /// latest pose only, and acquire at most one drawable per display tick.
    private func schedule(_ quality: StudioRenderer.Quality) {
        refinement?.cancel()
        refinement = nil
        requested = quality
        guard window?.occlusionState.contains(.visible) == true, !bounds.isEmpty else { return }
        if let link {
            link.isPaused = false
            return
        }
        let clock = displayLink(target: self, selector: #selector(advance))
        clock.preferredFrameRateRange = .init(minimum: 30, maximum: 60, preferred: 60)
        link = clock
        clock.add(to: .main, forMode: .common)
    }

    @objc private func advance() {
        guard window?.occlusionState.contains(.visible) == true, interaction.mode != nil, !bounds.isEmpty else {
            stopLink()
            return
        }
        guard !renderer.isBusy else { return }
        if interaction.isAnimating {
            interaction.advance()
            requested = interaction.isAnimating ? .moving : .settled
        }
        guard let quality = requested else { stopLink(); return }
        guard let drawable = canvas.nextDrawable() else {
            stopLink()
            return
        }
        requested = nil
        do {
            try renderer.draw(pose: interaction.pose, quality: quality, into: drawable.texture, present: drawable)
        } catch {
            stopLink()
            onFailure?(error)
            return
        }
        if !interaction.isAnimating {
            // Reuse the clock between drag events. There is no callback
            // while the pointer rests, even if the gesture has not ended.
            if quality == .moving {
                link?.isPaused = true
                // A user may hold an oblique angle for inspection. Refine it
                // once, without requiring a release or an idle display link.
                if !inLiveResize {
                    refinement = Task { [weak self] in
                        do { try await Task.sleep(for: .milliseconds(120)) }
                        catch { return }
                        guard !Task.isCancelled else { return }
                        self?.refinement = nil
                        self?.schedule(.settled)
                    }
                }
            } else {
                stopLink()
            }
        }
    }

    private func stopLink() {
        refinement?.cancel()
        refinement = nil
        link?.invalidate()
        link = nil
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: interaction.cursor)
    }

    private func select(at point: CGPoint) {
        let uv = SIMD2(Float(point.x / bounds.width), Float(point.y / bounds.height))
        if let part = renderer.projection?.select(at: uv) { onSelect?(part) }
    }
}
