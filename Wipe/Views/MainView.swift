import SwiftUI

struct CleaningLayout {
    static let railWidth: CGFloat = 32
    static let trackWidth: CGFloat = 24
    static let step: CGFloat = 26
    static let edge: CGFloat = 20
    static let footerHeight: CGFloat = 76
    static let minimumWidth: CGFloat = 480
    static let durationWidth: CGFloat = 104
    static let actionWidth: CGFloat = 148

    let width: CGFloat
    let height: CGFloat

    let indicatorOffset: CGSize

    init(size: CGSize, zoom: CGFloat = 1) {
        let sideInsets = (Self.edge + Self.railWidth) * 2
        let stageHeight = max(0, size.height - Self.footerHeight)
        width = min(size.width, max(Self.minimumWidth, (stageHeight * 1.2 + sideInsets + 16).rounded()))
        let viewport = max(0, width - sideInsets)
        let canvas = min(stageHeight, (viewport * 0.92).rounded())
        height = canvas + Self.footerHeight

        // The display rim reaches 37% of the viewport on either side of
        // the optical centre. Keep a common target for all three poses.
        let reach = min(viewport * 0.37, canvas * 0.52)
        let center = min((viewport + Self.railWidth) / 2, reach * zoom + 18 + Self.trackWidth / 2)
        // Follow the lower half of the lid, clear of the sloping palm rest.
        let lowerEdge = min(viewport * 0.133, canvas * 0.17)
        indicatorOffset = CGSize(width: center.rounded(), height: max(0, lowerEdge - Self.step * 1.5).rounded())
    }
}

struct MainView: View {
    @Bindable var session: CleaningSession
    @Binding var mode: CleaningMode
    @Binding var duration: CleaningDuration
    @State private var zoom = PreviewZoom()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var running: Bool { session.run != nil }

    var body: some View {
        GeometryReader { proxy in
            let metrics = CleaningLayout(size: proxy.size, zoom: zoom.scale)
            VStack(spacing: 0) {
                DevicePreview(mode: $mode, zoom: $zoom.scale, locked: running)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
                    .padding(.horizontal, CleaningLayout.railWidth)
                    .overlay {
                        if !running {
                            ModeRail(mode: $mode)
                                .frame(width: CleaningLayout.railWidth)
                                .overlay { RailScrollTarget(mode: $mode) }
                                .offset(metrics.indicatorOffset)
                        }
                    }
                controls
                    .frame(height: CleaningLayout.footerHeight, alignment: .top)
            }
            .padding(.horizontal, CleaningLayout.edge)
            .frame(width: metrics.width, height: metrics.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: CleaningLayout.minimumWidth, maxWidth: 864, minHeight: 320, maxHeight: 680)
        .focusedSceneValue(\.previewZoom, running ? nil : $zoom)
        .onChange(of: mode) { zoom = PreviewZoom() }
        .onChange(of: running) { zoom = PreviewZoom() }
        .alert(item: $session.issue) { issue in
            if issue == .access || issue == .keyboard {
                Alert(
                    title: Text(issue.title), message: Text(issue.message),
                    primaryButton: .default(Text("Open System Settings"), action: KeyboardFilter.requestAccess),
                    secondaryButton: .cancel(Text("Cancel"))
                )
            } else {
                Alert(title: Text(issue.title), message: Text(issue.message), dismissButton: .default(Text("OK")))
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                timer
                    .frame(width: CleaningLayout.durationWidth, height: 36)
                action
                    .frame(width: CleaningLayout.actionWidth)
            }
            if running {
                ExitHint(progress: session.holdProgress)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var timer: some View {
        if let run = session.run {
            HStack(spacing: 8) {
                ProgressView(value: Double(session.secondsRemaining), total: Double(run.duration.rawValue))
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                    .accessibilityHidden(true)
                Text(session.countdown)
                    .font(.title2.weight(.medium).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel("Time Remaining")
                    .accessibilityValue(session.countdown)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: session.secondsRemaining)
        } else {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                Text(duration.label).monospacedDigit()
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
            }
            .frame(width: CleaningLayout.durationWidth, height: 36)
            .accessibilityHidden(true)
            .durationMenuStyle()
            .overlay { DurationMenu(selection: $duration) }
        }
    }

    @ViewBuilder private var action: some View {
        if running {
            Button(action: session.finish) {
                Text("Stop Cleaning").frame(maxWidth: .infinity, minHeight: 24)
            }
            .controlSize(.large)
            .secondaryActionStyle()
        } else {
            Button {
                session.start(mode: mode, duration: duration)
            } label: {
                Text(mode.actionLabel)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: mode)
                    .frame(maxWidth: .infinity, minHeight: 24)
            }
            .controlSize(.large)
            .primaryActionStyle()
            .keyboardShortcut(.defaultAction)
        }
    }
}

private struct ModeRail: View {
    @Binding var mode: CleaningMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hovered: CleaningMode?
    @GestureState private var dragPosition: CGFloat?

    private let pages = CleaningMode.allCases
    private let step = CleaningLayout.step

    private var position: CGFloat {
        dragPosition ?? CGFloat(pages.firstIndex(of: mode) ?? 0)
    }

    private func clampedPosition(_ y: CGFloat) -> CGFloat {
        min(CGFloat(pages.count - 1), max(0, y / step - 0.5))
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(pages.enumerated()), id: \.element) { index, page in
                Button { mode = page } label: {
                    ModeMark(symbol: page.symbol, emphasis: max(0, 1 - abs(CGFloat(index) - position)))
                        .scaleEffect(hovered == page ? 1.1 : 1)
                        .frame(width: CleaningLayout.railWidth, height: step)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { hovered = page }
                    else if hovered == page { hovered = nil }
                }
                .accessibilityLabel(page.label)
                .accessibilityAddTraits(page == mode ? .isSelected : [])
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 4)
                .updating($dragPosition) { value, state, _ in
                    state = clampedPosition(value.location.y)
                }
                .onEnded { value in
                    mode = pages[Int(clampedPosition(value.location.y).rounded())]
                }
        )
        .background {
            Group {
                if reduceTransparency {
                    Capsule().fill(Color(nsColor: .controlBackgroundColor))
                } else if #available(macOS 26, *) {
                    Capsule().fill(.clear).glassEffect(.clear, in: .capsule)
                } else {
                    Capsule().fill(.thinMaterial)
                }
            }
            .frame(width: CleaningLayout.trackWidth)
            .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: mode)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Cleaning Mode")
    }
}

/// Each mark expands out of its own dot. During a drag the neighboring
/// symbols share the same continuous position, including on reversal.
private struct ModeMark: View, Animatable {
    let symbol: String
    var emphasis: CGFloat

    var animatableData: CGFloat {
        get { emphasis }
        set { emphasis = newValue }
    }

    var body: some View {
        let expansion = min(1, max(0, emphasis))
        ZStack {
            Circle()
                .fill(.secondary)
                .frame(width: 4, height: 4)
                .scaleEffect(1 + expansion * 0.8)
                .opacity(max(0, 1 - expansion * 1.8))
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .frame(width: 15, height: 14)
                .scaleEffect(0.28 + 0.72 * expansion)
                .opacity(min(1, expansion * 1.4))
        }
    }
}

/// AppKit owns the entire menu hit area, including the space around its label.
/// A borderless SwiftUI Menu would only accept clicks on its intrinsic text.
private struct DurationMenu: NSViewRepresentable {
    @Binding var selection: CleaningDuration

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: true)
        button.isBordered = false
        (button.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        button.setAccessibilityLabel(String(localized: "Cleaning Duration"))
        button.addItem(withTitle: "")
        for item in CleaningDuration.allCases {
            button.addItem(withTitle: item.label)
            button.lastItem?.tag = item.rawValue
        }
        button.target = context.coordinator
        button.action = #selector(Coordinator.selectDuration(_:))
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.selection = $selection
        button.setAccessibilityValue(selection.label)
        for item in button.itemArray.dropFirst() {
            item.state = item.tag == selection.rawValue ? .on : .off
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    final class Coordinator: NSObject {
        var selection: Binding<CleaningDuration>
        init(selection: Binding<CleaningDuration>) { self.selection = selection }

        @objc func selectDuration(_ sender: NSPopUpButton) {
            if let duration = CleaningDuration(rawValue: sender.selectedTag()) {
                selection.wrappedValue = duration
            }
        }
    }
}

private extension View {
    @ViewBuilder func durationMenuStyle() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.interactive(), in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
        }
    }

    @ViewBuilder func primaryActionStyle() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent).tint(Color.accentColor)
        } else {
            buttonStyle(.borderedProminent).tint(Color.accentColor)
        }
    }

    @ViewBuilder func secondaryActionStyle() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}

struct ExitHint: View {
    let progress: Double
    var onGlass = false

    var body: some View {
        HStack(spacing: 6) {
            Text("Hold")
            Text(verbatim: "esc")
                .font(.system(.caption, design: .rounded, weight: .medium))
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background {
                    let key = RoundedRectangle(cornerRadius: 5)
                    key.strokeBorder(.secondary.opacity(0.45), lineWidth: 1)
                    if progress > 0 {
                        GeometryReader { proxy in
                            Rectangle()
                                .fill(Color.accentColor.opacity(0.58))
                                .frame(width: proxy.size.width * progress)
                        }
                        .clipShape(key)
                    }
                }
            Text("for 2s to stop")
        }
        .font(.callout)
        .foregroundStyle(onGlass ? .white.opacity(0.83) : (progress > 0 ? Color.primary : .secondary))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("Hold Escape for 2 seconds to stop cleaning")
        .accessibilityValue(progress > 0 ? progress.formatted(.percent) : "")
    }
}

#Preview {
    MainView(session: CleaningSession(), mode: .constant(.both), duration: .constant(.oneMinute))
        .frame(width: 552, height: 428)
}
