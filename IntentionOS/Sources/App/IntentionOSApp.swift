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
    var secondaryOverlays: [SecondaryOverlayController] = []
    var borderControllers: [BorderWindowController] = []
    var breakGlassController: BreakGlassWindowController?

    // System observers
    var wakeObserver: NSObjectProtocol?
    var unlockObserver: NSObjectProtocol?
    var screenChangeObserver: NSObjectProtocol?

    // State
    enum AppState {
        case overlay
        case desktop
        case breakGlass
    }
    var state: AppState = .overlay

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

        showOverlay()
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

        if state != .overlay {
            showOverlay()
        }
    }

    private func handleScreenChange() {
        if state == .overlay {
            showOverlay()
        } else if state == .desktop {
            showBorder()
        }
    }

    private func injectDigest() {
        if let digest = eventInjector.produceDigest() {
            injectIntoPTY(digest)
        }
    }

    private func injectIntoPTY(_ text: String) {
        guard state != .breakGlass else { return }
        terminalWindowController?.sendToProcess(text)
    }

    // MARK: - Claude Management

    private func startClaude() {
        guard let controller = terminalWindowController else { return }

        controller.onProcessExit = { [weak self] exitCode in
            print("Claude process exited with status \(exitCode)")
            if self?.state == .overlay {
                self?.showBreakGlass()
            }
        }

        controller.onSignal = { [weak self] signal in
            switch signal {
            case .arrive:
                self?.transitionToDesktop()
            case .engage:
                self?.showOverlay()
            }
        }

        controller.startClaude()
    }

    // MARK: - State Transitions

    private func showOverlay() {
        state = .overlay

        borderControllers.forEach { $0.hide() }

        if terminalWindowController == nil, let screen = NSScreen.main {
            terminalWindowController = TerminalWindowController(screen: screen)
        }

        if let window = terminalWindowController?.window {
            window.alphaValue = 0
            window.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                window.animator().alphaValue = 1
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func transitionToDesktop() {
        state = .desktop

        if let window = terminalWindowController?.window {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.3
                window.animator().alphaValue = 0
            }, completionHandler: {
                window.orderOut(nil)
                window.alphaValue = 1  // Reset for next show
            })
        }

        showBorder()
    }

    private func showBorder() {
        borderControllers.forEach { $0.hide() }
        borderControllers = []

        for screen in NSScreen.screens {
            let controller = BorderWindowController(screen: screen)
            controller.show()
            borderControllers.append(controller)
        }
    }

    private func showBreakGlass() {
        state = .breakGlass

        terminalWindowController?.window?.orderOut(nil)
        borderControllers.forEach { $0.hide() }

        if let screen = NSScreen.main {
            breakGlassController = BreakGlassWindowController(screen: screen, onDismiss: { [weak self] in
                self?.breakGlassController?.close()
                self?.breakGlassController = nil
                self?.state = .desktop
            })
        }
    }
}
