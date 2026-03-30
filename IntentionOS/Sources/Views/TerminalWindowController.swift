import AppKit

class TerminalWindowController: NSWindowController {
    let terminalView: TerminalView

    convenience init(screen: NSScreen) {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true

        self.init(window: window)

        window.contentView = terminalView
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
    }

    override init(window: NSWindow?) {
        terminalView = TerminalView(frame: window?.frame ?? .zero)
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }
}

/// Simple overlay for secondary monitors.
class SecondaryOverlayController: NSWindowController {
    convenience init(screen: NSScreen) {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.ignoresMouseEvents = true

        self.init(window: window)

        let label = NSTextField(labelWithString: "Conversation in progress on main display")
        label.font = .systemFont(ofSize: 18, weight: .light)
        label.textColor = .init(white: 1.0, alpha: 0.4)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView(frame: screen.frame)
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.cgColor
        container.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])

        window.contentView = container
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
    }
}
