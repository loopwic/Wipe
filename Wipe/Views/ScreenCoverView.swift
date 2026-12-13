import SwiftUI

struct ScreenCoverView: View {
    let session: CleaningSession
    let covers: ScreenCovers
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // A cloth on a touch display must not activate the exit button. Keep
    // standard accessibility activation and the mouse/trackpad exit path.
    @ViewBuilder private var finishControl: some View {
        let button = Button("Stop Cleaning", action: session.finish).controlSize(.large)
        if #available(macOS 27.0, *) {
            button.allowsHitTesting(false)
                .overlay {
                    Color.clear.contentShape(Capsule())
                        .onTapGesture(inputKinds: [.pointer, .indirectTouch]) { _ in session.finish() }
                        .accessibilityHidden(true)
                }
                .accessibilityAction { session.finish() }
        } else {
            button
        }
    }

    private var countdown: some View {
        Label(session.countdown, systemImage: session.run?.mode.locksKeys == true ? "lock.fill" : "timer")
            .font(.headline.monospacedDigit())
            .contentTransition(.numericText(countsDown: true))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: session.secondsRemaining)
            .accessibilityLabel("Time Remaining")
            .accessibilityValue(session.countdown)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            if covers.controlsVisible {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) {
                        countdown
                        Divider().frame(height: 18)
                        ExitHint(progress: session.holdProgress, onGlass: true)
                        finishControl
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 16)
                    .coverMaterial()
                    VStack(spacing: 10) {
                        HStack(spacing: 20) {
                            countdown
                            finishControl
                        }
                        ExitHint(progress: session.holdProgress, onGlass: true)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 18)
                    .coverMaterial()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 40)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: covers.controlsVisible)
    }
}

private extension View {
    @ViewBuilder func coverMaterial() -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: .rect(cornerRadius: 24))
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        }
    }
}
