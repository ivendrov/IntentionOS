import SwiftUI
import AppKit
import ApplicationServices

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    static var shared: AppDelegate?

    // Core components
    let eventLogger = EventLogger()
    // Signal detection is handled by SignalDetectingTerminalView
    var eventInjector: EventInjector!
    let watchListManager = WatchListManager()
    let summaryManager = SummaryManager()
    var accessibilityMonitor: AccessibilityMonitor?

    // Window controllers
    var terminalWindowController: TerminalWindowController?

    // System observers
    var wakeObserver: NSObjectProtocol?
    var unlockObserver: NSObjectProtocol?
    var screenChangeObserver: NSObjectProtocol?

    // Timers
    var digestTimer: Timer?
    var summaryTimer: Timer?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self

        NSApp.setActivationPolicy(.regular)

        Paths.ensureDirectoryExists()

        eventInjector = EventInjector(watchListManager: watchListManager)

        LocalHTTPServer.shared.onURLReport = { [weak self] url, title, event in
            self?.handleURLReport(url: url, title: title, event: event)
        }
        LocalHTTPServer.shared.start()

        setupSystemObservers()

        digestTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.injectDigest()
        }

        summaryTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.summaryManager.updateSummary()
        }

        if hasAccessibilityPermission() {
            setupAccessibilityMonitor()
        } else {
            requestAccessibilityPermission()
        }

        showWindow()
        startClaude()
    }

    func applicationWillTerminate(_ notification: Notification) {
        terminalWindowController?.swiftTermView.process?.terminate()
        digestTimer?.invalidate()
        summaryTimer?.invalidate()
        LocalHTTPServer.shared.stop()

        if let obs = wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(obs) }
        if let obs = unlockObserver { DistributedNotificationCenter.default().removeObserver(obs) }
        if let obs = screenChangeObserver { NotificationCenter.default.removeObserver(obs) }
    }

    // MARK: - Accessibility

    private func hasAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)

        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            if self?.hasAccessibilityPermission() == true {
                timer.invalidate()
                self?.setupAccessibilityMonitor()
            }
        }
    }

    private func setupAccessibilityMonitor() {
        accessibilityMonitor = AccessibilityMonitor()
        accessibilityMonitor?.onAppFocused = { [weak self] bundleId, appName in
            self?.handleAppFocus(bundleId: bundleId, appName: appName)
        }
        accessibilityMonitor?.startMonitoring()
    }

    // MARK: - System Observers

    private func setupSystemObservers() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.handleWake()
        }

        unlockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.handleWake()
        }

        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.handleScreenChange()
        }
    }

    // MARK: - Event Handling

    private func handleAppFocus(bundleId: String, appName: String) {
        eventLogger.logAppFocus(bundleId: bundleId, appName: appName)

        if let immediate = eventInjector.processEvent(.appFocus(bundleId: bundleId, appName: appName)) {
            injectIntoPTY(immediate)
        }
    }

    private func handleURLReport(url: String, title: String, event: String) {
        eventLogger.logURLChange(url: url, title: title)

        if let immediate = eventInjector.processEvent(.urlChange(url: url, title: title)) {
            injectIntoPTY(immediate)
        }
    }

    private func handleWake() {
        eventLogger.logWake()

        if let immediate = eventInjector.processEvent(.wake) {
            injectIntoPTY(immediate)
        }

        bringWindowToFront()
    }

    private func handleScreenChange() {
        // Nothing to do — window is a normal window, macOS handles screen changes
    }

    private func injectDigest() {
        if let digest = eventInjector.produceDigest() {
            injectIntoPTY(digest)
        }
    }

    private func injectIntoPTY(_ text: String) {
        terminalWindowController?.sendToProcess(text)
    }

    // MARK: - Claude Management

    private func startClaude() {
        guard let controller = terminalWindowController else { return }

        controller.onProcessExit = { exitCode in
            print("Claude process exited with status \(exitCode)")
        }

        controller.onSignal = { [weak self] signal in
            switch signal {
            case .engage:
                self?.bringWindowToFront()
            case .arrive:
                break // No longer used
            }
        }

        controller.startClaude()
    }

    // MARK: - Window Management

    private func showWindow() {
        if terminalWindowController == nil, let screen = NSScreen.main {
            terminalWindowController = TerminalWindowController(screen: screen)
        }

        bringWindowToFront()
    }

    private func bringWindowToFront() {
        terminalWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
