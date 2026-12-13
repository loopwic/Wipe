import Testing
@testable import Wipe

struct CleaningTests {
    @Test(arguments: CleaningDuration.allCases)
    func timerUsesElapsedTime(duration: CleaningDuration) {
        let now = ContinuousClock.now
        let run = CleaningRun(mode: .keyboard, duration: duration, now: now)
        let end = now + .seconds(duration.rawValue)
        #expect(run.secondsRemaining(at: now) == duration.rawValue)
        #expect(run.secondsRemaining(at: now + .milliseconds(990)) == duration.rawValue)
        #expect(run.secondsRemaining(at: end - .milliseconds(1)) == 1)
        #expect(!run.isFinished(at: end - .milliseconds(1)))
        #expect(run.isFinished(at: end))
        #expect(run.secondsRemaining(at: end + .seconds(5)) == 0)
    }

    @Test func shortEscapeDoesNotAccumulate() {
        let now = ContinuousClock.now
        var run = CleaningRun(mode: .keyboard, duration: .oneMinute, now: now)
        run.escapeChanged(isDown: true, at: now)
        #expect(run.escapeProgress(at: now + .seconds(1)) == 0.5)
        run.escapeChanged(isDown: false, at: now + .milliseconds(1999))
        run.escapeChanged(isDown: true, at: now + .seconds(2))
        #expect(!run.isFinished(at: now + .seconds(3)))
        #expect(run.isFinished(at: now + .seconds(4)))
    }

    @Test func heldEscapeSurvivesAutoRepeatAndDelayedTimer() {
        let now = ContinuousClock.now
        var run = CleaningRun(mode: .screen, duration: .oneMinute, now: now)
        run.escapeChanged(isDown: true, at: now)
        run.escapeChanged(isDown: true, at: now + .milliseconds(1500))
        run.escapeChanged(isDown: false, at: now + .seconds(2))
        #expect(run.isFinished(at: now + .milliseconds(2001)))
    }
}

@MainActor
struct SessionTests {
    private let keys = TestKeyboard()
    private let covers = TestCovers()

    @Test(arguments: CleaningMode.allCases)
    func usesOnlySelectedResourcesAndRestoresThem(_ mode: CleaningMode) {
        let session = CleaningSession(keyboard: keys, covers: covers)
        session.start(mode: mode, duration: .halfMinute)
        #expect(keys.isActive == (mode != .screen))
        #expect(covers.visible == (mode != .keyboard))
        #expect(session.countdown == "0:30")
        session.start(mode: .both, duration: .fiveMinutes)
        #expect(session.run?.duration == .halfMinute)
        session.tick(at: .now + .seconds(31))
        #expect(session.run == nil)
        #expect(!keys.isActive && !covers.visible)
        session.finish()
        #expect(session.issue == nil)
    }

    @Test func deniedPermissionDoesNotShowBlackScreen() {
        let session = CleaningSession(keyboard: keys, covers: covers)
        keys.error = .needsAccess
        session.start(mode: .both, duration: .oneMinute)
        #expect(session.issue == .access)
        #expect(!covers.visible && !keys.isActive)
        #expect(session.run == nil)
        session.start(mode: .screen, duration: .oneMinute)
        #expect(session.issue == nil)
        #expect(covers.visible)
        session.finish()
    }

    @Test func unavailableKeyboardCannotStart() {
        let session = CleaningSession(keyboard: keys, covers: covers)
        keys.error = .unavailable
        session.start(mode: .keyboard, duration: .oneMinute)
        #expect(session.issue == .keyboard)
        #expect(session.run == nil)
    }

    @Test func cancellationWhileCreatingWindowsCannotLeaveAnOrphanCover() {
        let session = CleaningSession(keyboard: keys, covers: covers)
        covers.interruptDuringShow = true
        session.start(mode: .both, duration: .oneMinute)
        #expect(!keys.isActive && !covers.visible)
        #expect(session.issue == .screen)
        #expect(session.run == nil)
    }

    @Test func interruptedTapReleasesScreens() {
        let session = CleaningSession(keyboard: keys, covers: covers)
        session.start(mode: .both, duration: .twoMinutes)
        keys.isActive = false
        session.tick(at: .now)
        #expect(!covers.visible)
        #expect(session.run == nil)
        #expect(session.issue == .interrupted)
    }

    @Test func escapeReleasesBothAndNextSessionStartsFresh() {
        let session = CleaningSession(keyboard: keys, covers: covers)
        session.start(mode: .both, duration: .twoMinutes)
        keys.onEscape?(true)
        session.tick(at: .now + .seconds(3))
        #expect(!keys.isActive && !covers.visible)
        #expect(session.run == nil)
        session.start(mode: .keyboard, duration: .oneMinute)
        #expect(session.holdProgress == 0)
        #expect(session.countdown == "1:00")
        session.finish()
        #expect(!keys.isActive)
    }
}

private final class TestKeyboard: KeyboardBlocking {
    var error: KeyboardFilter.Failure?
    var isActive = false
    var onEscape: ((Bool) -> Void)?

    func start(onEscape: @escaping (Bool) -> Void) throws(KeyboardFilter.Failure) {
        if let error { throw error }
        isActive = true
        self.onEscape = onEscape
    }

    func stop() {
        isActive = false
        onEscape = nil
    }
}

private final class TestCovers: ScreenCovering {
    var interruptDuringShow = false
    var visible = false

    func show(for session: CleaningSession) -> Bool {
        if interruptDuringShow { session.finish() }
        visible = true
        return true
    }

    func dismiss() { visible = false }
    func update(at now: CleaningRun.Instant, holdingEscape: Bool) {}
}
