import SwiftUI

@main
struct WipeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    @AppStorage("mode") private var mode = CleaningMode.both
    @AppStorage("duration") private var duration = CleaningDuration.oneMinute

    var body: some Scene {
        Window("Wipe", id: "main") {
            MainView(session: delegate.session, mode: $mode, duration: $duration)
                .onDisappear { delegate.session.finish() }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 552, height: 456)
        .defaultPosition(.center)
        .commands {
            PreviewCommands()
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Cleaning") {
                Picker("Cleaning Mode", selection: $mode) {
                    Text(CleaningMode.keyboard.label).tag(CleaningMode.keyboard).keyboardShortcut("1")
                    Text(CleaningMode.screen.label).tag(CleaningMode.screen).keyboardShortcut("2")
                    Text(CleaningMode.both.label).tag(CleaningMode.both).keyboardShortcut("3")
                }
                .pickerStyle(.inline)
                .disabled(delegate.session.run != nil)
                Divider()
                if delegate.session.run != nil {
                    Button("Stop Cleaning", action: delegate.session.finish)
                } else {
                    Button(mode.actionLabel) { delegate.session.start(mode: mode, duration: duration) }
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let session = CleaningSession()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(endCleaning), name: name, object: nil)
        }
    }

    @objc private func endCleaning() {
        session.finish()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if session.run?.mode.coversScreens == true { session.finish() }
    }

    func applicationWillResignActive(_ notification: Notification) {
        if session.run?.mode.coversScreens == true { session.finish() }
    }

    func applicationWillHide(_ notification: Notification) { session.finish() }

    func applicationWillTerminate(_ notification: Notification) { session.finish() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
