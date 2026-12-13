import AppKit
import Observation

protocol KeyboardBlocking: AnyObject {
    var isActive: Bool { get }
    func start(onEscape: @escaping (Bool) -> Void) throws(KeyboardFilter.Failure)
    func stop()
}

protocol ScreenCovering: AnyObject {
    func show(for session: CleaningSession) -> Bool
    func update(at now: CleaningRun.Instant, holdingEscape: Bool)
    func dismiss()
}

@Observable
final class CleaningSession {
    enum Issue: Identifiable {
        case access, keyboard, interrupted, screen

        var id: Self { self }
        var title: String {
            switch self {
            case .access: String(localized: "Allow Wipe to Lock the Keyboard")
            case .keyboard: String(localized: "Couldn’t Lock the Keyboard")
            case .interrupted: String(localized: "Keyboard Lock Interrupted")
            case .screen: String(localized: "Couldn’t Cover All Displays")
            }
        }
        var message: String {
            switch self {
            case .access:
                String(localized: "In System Settings > Privacy & Security > Accessibility, turn on Wipe. Then return here to start cleaning. Wipe only blocks keystrokes during cleaning and never records what you type.")
            case .keyboard:
                String(localized: "Cleaning hasn’t started. Check Wipe’s Accessibility permission and click outside any password field before trying again.")
            case .interrupted:
                String(localized: "Stop wiping the keyboard. macOS stopped blocking keystrokes, so Wipe ended the cleaning session.")
            case .screen:
                String(localized: "Cleaning hasn’t started. Check your display connections and try again.")
            }
        }
    }

    private(set) var run: CleaningRun?
    private(set) var secondsRemaining = 0
    private(set) var holdProgress = 0.0
    var issue: Issue?

    private let keyboard: any KeyboardBlocking
    private let covers: any ScreenCovering
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?

    init(keyboard: any KeyboardBlocking = KeyboardFilter(), covers: any ScreenCovering = ScreenCovers()) {
        self.keyboard = keyboard
        self.covers = covers
    }

    var countdown: String {
        String(format: "%d:%02d", secondsRemaining / 60, secondsRemaining % 60)
    }

    func start(mode: CleaningMode, duration: CleaningDuration) {
        guard run == nil else { return }
        issue = nil

        if mode.locksKeys {
            do {
                try keyboard.start { [weak self] down in self?.escapeChanged(isDown: down) }
            } catch {
                issue = error == .needsAccess ? .access : .keyboard
                return
            }
        }

        run = CleaningRun(mode: mode, duration: duration, now: .now)
        secondsRemaining = duration.rawValue
        if mode.coversScreens {
            let ready = covers.show(for: self)
            // AppKit may send a lifecycle notification during window creation.
            // Always roll back any resources created after synchronous cancellation.
            guard ready, run != nil else {
                finish()
                issue = .screen
                return
            }
        }

        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled],
            reason: String(localized: "Cleaning in progress")
        )
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(at: .now) }
        }
        ticker = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func escapeChanged(isDown: Bool) {
        run?.escapeChanged(isDown: isDown, at: .now)
    }

    func tick(at now: CleaningRun.Instant) {
        guard let run else { return }

        if run.mode.locksKeys && !keyboard.isActive {
            finish()
            issue = .interrupted
            return
        }
        if run.isFinished(at: now) {
            finish()
            return
        }

        let seconds = run.secondsRemaining(at: now)
        if secondsRemaining != seconds { secondsRemaining = seconds }
        let progress = run.escapeProgress(at: now)
        if holdProgress != progress { holdProgress = progress }
        if run.mode.coversScreens {
            covers.update(at: now, holdingEscape: progress > 0)
        }
    }

    func finish() {
        ticker?.invalidate()
        ticker = nil
        keyboard.stop()
        run = nil
        covers.dismiss()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        holdProgress = 0
        secondsRemaining = 0
    }
}
