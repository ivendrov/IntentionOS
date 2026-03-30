import AppKit
import SwiftTerm

/// Subclass of LocalProcessTerminalView that intercepts PTY output
/// to detect /arrive and /engage signal commands from Claude.
class SignalDetectingTerminalView: LocalProcessTerminalView {

    var onSignal: ((Signal) -> Void)?
    private let signalParser = SignalParser()

    override func dataReceived(slice: ArraySlice<UInt8>) {
        // Scan for signals in the raw output
        if let text = String(bytes: slice, encoding: .utf8) {
            let signals = signalParser.parse(text)
            for signal in signals {
                DispatchQueue.main.async { [weak self] in
                    self?.onSignal?(signal)
                }
            }
        }

        // Always pass through to render
        super.dataReceived(slice: slice)
    }
}
