import AppKit

class TerminalView: NSView {
    var onKeyInput: ((String) -> Void)?

    private let textView: NSTextView
    private let scrollView: NSScrollView
    private let font = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)

    override var acceptsFirstResponder: Bool { true }

    override init(frame: NSRect) {
        scrollView = NSScrollView(frame: frame)
        textView = NSTextView(frame: frame)
        super.init(frame: frame)
        setupViews()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private func setupViews() {
        textView.isEditable = false
        textView.isSelectable = true
        textView.backgroundColor = .black
        textView.textColor = .white
        textView.font = font
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.insertionPointColor = .white
        textView.textContainerInset = NSSize(width: 20, height: 20)

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.backgroundColor = .black
        scrollView.drawsBackground = true

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    }

    func appendOutput(_ text: String) {
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: NSColor.white
        ])
        textView.textStorage?.append(attributed)
        textView.scrollToEndOfDocument(nil)
    }

    func clear() {
        textView.string = ""
    }

    override func keyDown(with event: NSEvent) {
        guard let characters = event.characters else { return }

        switch event.keyCode {
        case 36: onKeyInput?("\r")           // Return
        case 51: onKeyInput?("\u{7f}")       // Backspace
        case 53: onKeyInput?("\u{1b}")       // Escape
        case 126: onKeyInput?("\u{1b}[A")    // Up arrow
        case 125: onKeyInput?("\u{1b}[B")    // Down arrow
        case 124: onKeyInput?("\u{1b}[C")    // Right arrow
        case 123: onKeyInput?("\u{1b}[D")    // Left arrow
        default: onKeyInput?(characters)
        }
    }

    override func flagsChanged(with event: NSEvent) {
        // Don't forward modifier-only key events
    }
}
