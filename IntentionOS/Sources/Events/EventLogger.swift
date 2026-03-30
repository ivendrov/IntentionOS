import Foundation

class EventLogger {
    private let logFile: URL
    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df
    }()

    init(logFile: URL = Paths.eventsLog) {
        self.logFile = logFile
        if !FileManager.default.fileExists(atPath: logFile.path) {
            FileManager.default.createFile(atPath: logFile.path, contents: nil)
        }
    }

    func logAppFocus(bundleId: String, appName: String) {
        appendLine("APP_FOCUS \(bundleId) \"\(appName)\"")
    }

    func logURLChange(url: String, title: String) {
        appendLine("URL_CHANGE \(url) \"\(title)\"")
    }

    func logWake() {
        appendLine("WAKE")
    }

    func logIdleStart() {
        appendLine("IDLE_START")
    }

    func logIdleEnd() {
        appendLine("IDLE_END")
    }

    func recentEvents(count: Int) -> [String] {
        guard let content = try? String(contentsOf: logFile, encoding: .utf8) else { return [] }
        let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
        return Array(lines.suffix(count))
    }

    func todayEvents() -> [String] {
        let todayPrefix = dateFormatter.string(from: Date()).prefix(10)
        guard let content = try? String(contentsOf: logFile, encoding: .utf8) else { return [] }
        return content.components(separatedBy: "\n").filter { $0.hasPrefix(String(todayPrefix)) }
    }

    private func appendLine(_ event: String) {
        let timestamp = dateFormatter.string(from: Date())
        let line = "\(timestamp) \(event)\n"

        if let handle = try? FileHandle(forWritingTo: logFile) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8)!)
            handle.closeFile()
        }
    }
}
