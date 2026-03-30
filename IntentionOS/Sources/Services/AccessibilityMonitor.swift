import AppKit
import ApplicationServices

class AccessibilityMonitor {
    var onAppFocused: ((String, String) -> Void)? // (bundleId, appName)

    private var lastFocusedApp: String?
    private var workspaceObserver: NSObjectProtocol?

    func startMonitoring() {
        guard checkAccessibilityPermissions() else {
            print("Accessibility permissions not granted")
            requestAccessibilityPermissions()
            return
        }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleAppActivation(notification)
        }

        if let frontmost = NSWorkspace.shared.frontmostApplication {
            handleAppChange(app: frontmost)
        }
    }

    func stopMonitoring() {
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            workspaceObserver = nil
        }
    }

    private func checkAccessibilityPermissions() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private func requestAccessibilityPermissions() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private func handleAppActivation(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        handleAppChange(app: app)
    }

    private func handleAppChange(app: NSRunningApplication) {
        guard let bundleId = app.bundleIdentifier else { return }
        if bundleId == Bundle.main.bundleIdentifier { return }
        if bundleId == lastFocusedApp { return }
        lastFocusedApp = bundleId

        let appName = app.localizedName ?? bundleId
        onAppFocused?(bundleId, appName)
    }
}
