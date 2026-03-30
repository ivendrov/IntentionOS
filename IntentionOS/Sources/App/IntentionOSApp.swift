import SwiftUI
import AppKit
import ApplicationServices

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    static var shared: AppDelegate?

    // Core components
    let eventLogger = EventLogger()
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

        setupMainMenu()

        NSApp.setActivationPolicy(.regular)

        Paths.ensureDirectoryExists()

        eventInjector = EventInjector(watchListManager: watchListManager)

        LocalHTTPServer.shared.onURLReport = { [weak self] url, title, event in
            self?.handleURLReport(url: url, title: title, event: event)
        }
        LocalHTTPServer.shared.onEngage = { [weak self] in
            self?.bringWindowToFront()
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

        // On initial app launch (login), assert focus once after other apps restore
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.bringWindowToFront()
        }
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

    // MARK: - Menu

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit IntentionOS", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (enables Cmd+C, Cmd+V, Cmd+A)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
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

        // User switched away from our window — flush any queued events
        flushPendingInjections()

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

        // Don't bring window to front — let Claude decide whether to /engage
        // User might just be coming back from the bathroom
    }

    private func handleScreenChange() {
        // Nothing to do — window is a normal window, macOS handles screen changes
    }

    private func injectDigest() {
        if let digest = eventInjector.produceDigest() {
            injectIntoPTY(digest)
        }
    }

    private var windowIsFocused: Bool {
        NSApp.isActive && terminalWindowController?.window?.isKeyWindow == true
    }

    private func injectIntoPTY(_ text: String) {
        // Don't inject while user is actively typing in the terminal
        guard !windowIsFocused else {
            // Queue it for when they tab away
            pendingInjections.append(text)
            return
        }
        // Submit as a message (append Enter)
        terminalWindowController?.sendToProcess(text + "\r")
    }

    private var pendingInjections: [String] = []

    /// Called when our app loses focus — flush any pending injections
    private func flushPendingInjections() {
        guard !pendingInjections.isEmpty else { return }
        let combined = pendingInjections.joined()
        pendingInjections.removeAll()
        terminalWindowController?.sendToProcess(combined + "\r")
    }

    // MARK: - Claude Management

    private func startClaude() {
        guard let controller = terminalWindowController else { return }

        controller.onProcessExit = { exitCode in
            print("Claude process exited with status \(exitCode)")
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
        guard let window = terminalWindowController?.window else { return }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Enter native full-screen for friction
        if !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }
}
