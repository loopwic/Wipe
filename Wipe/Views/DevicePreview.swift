import SwiftUI
import os

struct DevicePreview: NSViewRepresentable {
    @Binding var mode: CleaningMode
    @Binding var zoom: CGFloat
    let locked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> StudioContainer { StudioContainer() }

    func updateNSView(_ container: StudioContainer, context: Context) {
        container.onSelect = { mode = $0 }
        container.onPage = { mode = $0.destination(from: mode) }
        container.onZoomChange = { zoom = $0 }
        container.configure(mode: mode, locked: locked, reduceMotion: reduceMotion, zoom: zoom)
    }
}

/// Trackpads delimit a gesture with phases. Wheels without phases use the gap
/// between ticks, so a fast burst advances once and a reversal responds at once.
nonisolated struct PreviewPaging {
    enum Direction {
        case next, previous

        func destination(from mode: CleaningMode) -> CleaningMode {
            let pages = CleaningMode.allCases
            guard let index = pages.firstIndex(of: mode) else { return mode }
            return pages[(index + (self == .next ? 1 : pages.count - 1)) % pages.count]
        }
    }

    private var horizontal: CGFloat = 0
    private var vertical: CGFloat = 0
    private var consumed = false
    private var lastTick: TimeInterval?
    private var wheelPage: Direction?

    mutating func direction(for event: NSEvent, enabled: Bool = true) -> Direction? {
        scroll(x: event.scrollingDeltaX, y: event.scrollingDeltaY,
               precise: event.hasPreciseScrollingDeltas, phase: event.phase,
               momentum: event.momentumPhase, at: event.timestamp, enabled: enabled)
    }

    mutating func scroll(x: CGFloat = 0, y: CGFloat, precise: Bool = true,
                         phase: NSEvent.Phase = [], momentum: NSEvent.Phase = [],
                         at time: TimeInterval, enabled: Bool = true) -> Direction? {
        guard momentum.isEmpty else { return nil }
        if phase.isEmpty {
            let newBurst = lastTick.map { time - $0 >= 0.18 } ?? true
            if newBurst { self = Self() }
            lastTick = time
            if vertical * y < 0 { vertical = 0; horizontal = 0 }
        } else if phase.contains(.began) {
            self = Self()
        } else if !phase.contains(.changed) {
            return nil
        }

        // If a drag or lock intervenes, the tail of that gesture cannot page.
        guard enabled else { consumed = true; return nil }
        guard !consumed else { return nil }
        horizontal += abs(x)
        vertical += y
        guard abs(vertical) >= (precise ? 32 : 1), abs(vertical) > horizontal * 1.5 else { return nil }
        let direction: Direction = vertical < 0 ? .next : .previous
        if phase.isEmpty {
            guard wheelPage != direction else { return nil }
            wheelPage = direction
        } else {
            consumed = true
        }
        return direction
    }
}

/// Handle wheels over the page indicators as well as the device. Clicks
/// and keyboard focus stay with the three native SwiftUI buttons.
struct RailScrollTarget: NSViewRepresentable {
    @Binding var mode: CleaningMode

    func makeNSView(context: Context) -> Surface { Surface() }

    func updateNSView(_ view: Surface, context: Context) {
        view.onPage = { mode = $0.destination(from: mode) }
    }

    final class Surface: NSView {
        private var paging = PreviewPaging()
        var onPage: ((PreviewPaging.Direction) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(point) : nil
        }

        override func scrollWheel(with event: NSEvent) {
            if let direction = paging.direction(for: event) { onPage?(direction) }
        }
    }
}

protocol PreviewSurface: NSView {
    var onSelect: ((CleaningMode) -> Void)? { get set }
    var onZoomChange: ((CGFloat) -> Void)? { get set }
    func configure(mode: CleaningMode, locked: Bool, reduceMotion: Bool)
    func setZoom(_ value: CGFloat)
}

/// Wait for a real window before loading GPU assets. SwiftUI also creates
/// these views for layout measurement and probes zero-sized frames.
final class StudioContainer: NSView {
    private var surface: (any PreviewSurface)?
    private var loading: Task<Void, Never>?
    private var mode: CleaningMode = .both
    private var locked = false
    private var reduceMotion = false
    private var zoom: CGFloat = 1
    private var paging = PreviewPaging()
    var onPage: ((PreviewPaging.Direction) -> Void)?
    var onZoomChange: ((CGFloat) -> Void)?
    var onSelect: ((CleaningMode) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else {
            paging = PreviewPaging()
            loading?.cancel()
            loading = nil
            return
        }
        guard surface == nil, loading == nil else { return }
        guard #available(macOS 15, *), let folder = Bundle.main.resourceURL?.appending(path: "Studio") else {
            install(LegacyPreview())
            return
        }
        loading = Task { [weak self] in
            do {
                let renderer = try await StudioRenderer(folder: folder)
                guard !Task.isCancelled else { return }
                let view = MetalPreview(renderer: renderer)
                view.onFailure = { [weak self] error in self?.fallBack(error) }
                self?.install(view)
            } catch {
                if !Task.isCancelled { self?.fallBack(error) }
            }
        }
    }

    private func fallBack(_ error: Error) {
        Logger(subsystem: "com.loopwic.Wipe", category: "Preview").error("Studio unavailable: \(error)")
        install(LegacyPreview())
    }

    private func install(_ view: any PreviewSurface) {
        surface?.removeFromSuperview()
        surface = view
        view.onSelect = { [weak self] mode in self?.onSelect?(mode) }
        view.onZoomChange = { [weak self] value in
            // Pinch updates already reached the renderer. Don't feed them
            // back as programmatic camera transitions on the next layout.
            self?.zoom = value
            self?.onZoomChange?(value)
        }
        view.configure(mode: mode, locked: locked, reduceMotion: reduceMotion)
        if zoom != 1 { view.setZoom(zoom) }
        if !bounds.isEmpty { view.frame = bounds }
        addSubview(view)
        if !reduceMotion, let layer = view.layer {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.18
            layer.add(fade, forKey: "reveal")
        }
        needsLayout = true
    }

    func configure(mode: CleaningMode, locked: Bool, reduceMotion: Bool, zoom: CGFloat) {
        let reset = self.mode != mode || self.locked != locked
        self.mode = mode
        self.locked = locked
        self.reduceMotion = reduceMotion
        surface?.configure(mode: mode, locked: locked, reduceMotion: reduceMotion)
        if reset || locked {
            self.zoom = 1
        } else if self.zoom != zoom {
            self.zoom = zoom
            surface?.setZoom(zoom)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        let manipulating = surface?.gestureRecognizers.contains { gesture in
            (gesture is NSPanGestureRecognizer || gesture is NSMagnificationGestureRecognizer)
                && (gesture.state == .began || gesture.state == .changed)
        } ?? false
        if let direction = paging.direction(for: event, enabled: !locked && !manipulating) {
            onPage?(direction)
        }
    }

    override func layout() {
        super.layout()
        guard !bounds.isEmpty else { return }
        surface?.frame = bounds
    }
}

/// Zoom lives in the active preview. The View menu, mouse controls and
/// trackpad all use the same magnification, even after a fractional pinch.
struct PreviewZoom: Equatable {
    var scale: CGFloat = 1

    static let range: ClosedRange<CGFloat> = 1...2.5
    var canEnlarge: Bool { scale < Self.range.upperBound }
    var canShrink: Bool { scale > Self.range.lowerBound }

    enum Step { case up, down }

    mutating func step(_ direction: Step) {
        let quarters = scale * 4
        let next = direction == .up ? quarters.rounded(.down) + 1 : quarters.rounded(.up) - 1
        scale = min(Self.range.upperBound, max(Self.range.lowerBound, next / 4))
    }
}

struct ZoomFocus: FocusedValueKey {
    typealias Value = Binding<PreviewZoom>
}

extension FocusedValues {
    var previewZoom: Binding<PreviewZoom>? {
        get { self[ZoomFocus.self] }
        set { self[ZoomFocus.self] = newValue }
    }
}

struct PreviewCommands: Commands {
    @FocusedBinding(\.previewZoom) private var zoom

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Divider()
            Button("Zoom In") { zoom?.step(.up) }
                .keyboardShortcut("+")
                .disabled(zoom?.canEnlarge != true)
            Button("Zoom Out") { zoom?.step(.down) }
                .keyboardShortcut("-")
                .disabled(zoom?.canShrink != true)
            Button("Actual Size") { zoom = PreviewZoom() }
                .keyboardShortcut("0")
                .disabled(zoom?.canShrink != true)
        }
    }
}
