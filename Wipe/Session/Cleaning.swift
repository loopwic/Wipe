import Foundation

nonisolated enum CleaningMode: String, CaseIterable, Identifiable {
    case keyboard, screen, both

    var id: Self { self }
    var locksKeys: Bool { self != .screen }
    var coversScreens: Bool { self != .keyboard }

    var symbol: String {
        switch self {
        case .keyboard: "keyboard"
        case .screen: "display"
        case .both: "laptopcomputer"
        }
    }

    var label: String {
        switch self {
        case .keyboard: String(localized: "Keyboard")
        case .screen: String(localized: "Screen")
        case .both: String(localized: "Keyboard & Screen")
        }
    }

    var actionLabel: String {
        switch self {
        case .keyboard: String(localized: "Clean Keyboard")
        case .screen: String(localized: "Clean Screen")
        case .both: String(localized: "Clean Both")
        }
    }
}

nonisolated enum CleaningDuration: Int, CaseIterable, Identifiable {
    case halfMinute = 30
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300

    var id: Self { self }
    var label: String {
        switch self {
        case .halfMinute: String(localized: "30 sec")
        case .oneMinute: String(localized: "1 min")
        case .twoMinutes: String(localized: "2 min")
        case .fiveMinutes: String(localized: "5 min")
        }
    }
}

/// Both deadlines use elapsed time. A delayed run loop must never extend the lock.
nonisolated struct CleaningRun {
    typealias Instant = ContinuousClock.Instant

    let mode: CleaningMode
    let duration: CleaningDuration
    private let deadline: Instant
    private var escapeStart: Instant?
    static let holdDuration: Duration = .seconds(2)

    init(mode: CleaningMode, duration: CleaningDuration, now: Instant) {
        self.mode = mode
        self.duration = duration
        self.deadline = now + .seconds(duration.rawValue)
    }

    mutating func escapeChanged(isDown: Bool, at now: Instant) {
        if isDown {
            if escapeStart == nil { escapeStart = now }
        } else if !isFinished(at: now) {
            escapeStart = nil
        }
    }

    func isFinished(at now: Instant) -> Bool {
        now >= deadline || escapeProgress(at: now) >= 1
    }

    func escapeProgress(at now: Instant) -> Double {
        guard let escapeStart else { return 0 }
        return min(1, max(0, (now - escapeStart) / Self.holdDuration))
    }

    func secondsRemaining(at now: Instant) -> Int {
        let seconds = (deadline - now) / .seconds(1)
        return min(duration.rawValue, max(0, Int(seconds.rounded(.up))))
    }
}
