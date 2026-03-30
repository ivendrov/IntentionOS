import Foundation

enum Signal: Equatable {
    case arrive
    case engage
}

class SignalParser {
    private var buffer: String = ""

    /// Parse a chunk of PTY output. Returns any signals found in complete lines.
    func parse(_ chunk: String) -> [Signal] {
        buffer += chunk
        var signals: [Signal] = []

        while let newlineIndex = buffer.firstIndex(of: "\n") {
            let line = String(buffer[buffer.startIndex..<newlineIndex]).trimmingCharacters(in: .whitespaces)
            buffer = String(buffer[buffer.index(after: newlineIndex)...])

            if let signal = parseSignal(from: line) {
                signals.append(signal)
            }
        }

        return signals
    }

    /// Remove signal lines from output (so they don't display in terminal)
    func stripSignals(from text: String) -> String {
        text.components(separatedBy: "\n")
            .filter { parseSignal(from: $0.trimmingCharacters(in: .whitespaces)) == nil }
            .joined(separator: "\n")
    }

    private func parseSignal(from line: String) -> Signal? {
        switch line {
        case "/arrive": return .arrive
        case "/engage": return .engage
        default: return nil
        }
    }
}
