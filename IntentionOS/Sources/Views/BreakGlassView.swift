import SwiftUI
import AppKit

struct BreakGlassPrompt: View {
    @State private var typedText: String = ""
    var onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)

            VStack(spacing: 24) {
                Text("Claude is unavailable")
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(.white.opacity(0.8))

                Text("Type \"I'm here\" to continue")
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.5))

                TextField("", text: $typedText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .medium, design: .monospaced))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .frame(width: 300)
                    .padding(12)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(10)
                    .onSubmit {
                        if typedText.lowercased().trimmingCharacters(in: .whitespaces) == "i'm here" {
                            onDismiss()
                        }
                    }
            }
        }
    }
}

class BreakGlassWindowController: NSWindowController {
    convenience init(screen: NSScreen, onDismiss: @escaping () -> Void) {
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

        self.init(window: window)

        let hostingView = NSHostingView(rootView: BreakGlassPrompt(onDismiss: onDismiss))
        window.contentView = hostingView
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
    }
}
