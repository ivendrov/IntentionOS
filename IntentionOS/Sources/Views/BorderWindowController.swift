import AppKit

class BorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        let borderColor = NSColor(red: 0.15, green: 0.25, blue: 0.6, alpha: 0.8)
        borderColor.setStroke()

        let path = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        path.lineWidth = 1.0
        path.stroke()
    }
}

class BorderWindowController: NSWindowController {
    convenience init(screen: NSScreen) {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = false
        window.hasShadow = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true

        self.init(window: window)

        let borderView = BorderView(frame: screen.frame)
        window.contentView = borderView
        window.setFrame(screen.frame, display: true)
    }

    func show() {
        window?.orderFront(nil)
    }

    func hide() {
        window?.orderOut(nil)
    }
}
