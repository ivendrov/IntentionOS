import AppKit
import SwiftTerm

/// Borderless window that accepts key events.
class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

class TerminalWindowController: NSWindowController, LocalProcessTerminalViewDelegate {

    let swiftTermView: SignalDetectingTerminalView
    var onProcessExit: ((Int32) -> Void)?
    var onSignal: ((Signal) -> Void)? {
        get { swiftTermView.onSignal }
        set { swiftTermView.onSignal = newValue }
    }

    convenience init(screen: NSScreen) {
        let window = KeyableWindow(
            contentRect: screen.visibleFrame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )

        window.level = .normal
        window.collectionBehavior = [.fullScreenPrimary]
        window.isOpaque = true
        window.hasShadow = true
        window.backgroundColor = .black
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true
        window.title = "IntentionOS"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden

        self.init(window: window)

        window.contentView = swiftTermView
        window.setFrame(screen.visibleFrame, display: true)
        window.makeKeyAndOrderFront(nil)

        // Make the terminal view fill the window
        swiftTermView.frame = window.contentView!.bounds
        swiftTermView.autoresizingMask = [.width, .height]

        // Ensure terminal accepts keyboard input
        window.makeFirstResponder(swiftTermView)
    }

    override init(window: NSWindow?) {
        swiftTermView = SignalDetectingTerminalView(frame: window?.frame ?? .zero)
        super.init(window: window)

        // Configure appearance
        swiftTermView.nativeBackgroundColor = .black
        swiftTermView.nativeForegroundColor = .white
        let termFont = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        swiftTermView.font = termFont
        swiftTermView.processDelegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private var claudeWorkingDirectory: String = Paths.intentionOSDir.path
    private var triedContinue = false
    private var claudeIsReady = false

    /// Start the claude process inside the terminal. Tries --continue first.
    func startClaude(workingDirectory: String = Paths.intentionOSDir.path) {
        claudeWorkingDirectory = workingDirectory
        triedContinue = true
        claudeIsReady = false
        launchClaude(args: ["--continue", "--dangerously-skip-permissions", "--add-dir", Paths.intentionOSDir.path, "--append-system-prompt-file", Paths.claudeMD.path])
    }

    /// Start fresh (no --continue) and inject a first-time greeting prompt.
    private func startClaudeFresh() {
        claudeIsReady = false
        launchClaude(args: ["--dangerously-skip-permissions", "--add-dir", Paths.intentionOSDir.path, "--append-system-prompt-file", Paths.claudeMD.path])

        // Wait for Claude to be ready, then inject a greeting prompt
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.sendToProcess("Hello! I just opened IntentionOS for the first time. What is this?\r")
        }
    }

    private func launchClaude(args: [String]) {
        let claudePath = findClaude()

        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "CLAUDECODE")
        env["TERM"] = "xterm-256color"
        let envArray = env.map { "\($0.key)=\($0.value)" }

        swiftTermView.startProcess(
            executable: claudePath,
            args: args,
            environment: envArray,
            execName: "claude",
            currentDirectory: claudeWorkingDirectory
        )
    }

    /// Send text to the running process (for event injection).
    func sendToProcess(_ text: String) {
        swiftTermView.send(txt: text)
    }

    // MARK: - LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        // Terminal resized — nothing to do
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        // If --continue failed (no prior session), retry fresh with greeting
        if triedContinue && (exitCode ?? 0) != 0 {
            triedContinue = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.startClaudeFresh()
            }
            return
        }
        onProcessExit?(exitCode ?? -1)
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        window?.title = title
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        // Not needed
    }

    // MARK: - Helpers

    private func findClaude() -> String {
        let candidates = [
            "/Users/ivan/.local/bin/claude",
            "/usr/local/bin/claude",
            "/opt/homebrew/bin/claude"
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return "claude"
    }
}

/// Placeholder for secondary monitors — currently unused since overlay is non-blocking.
class SecondaryOverlayController: NSWindowController {
    convenience init(screen: NSScreen) {
        self.init(window: nil)
    }
}
