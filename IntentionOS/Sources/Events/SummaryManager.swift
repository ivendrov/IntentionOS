import Foundation

class SummaryManager {
    private let eventsFile: URL
    private let summaryFile: URL

    init(eventsFile: URL = Paths.eventsLog, summaryFile: URL = Paths.summary) {
        self.eventsFile = eventsFile
        self.summaryFile = summaryFile
    }

    static func dateString(from date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df.string(from: date)
    }

    func updateSummary() {
        guard let content = try? String(contentsOf: eventsFile, encoding: .utf8) else { return }

        let today = SummaryManager.dateString(from: Date())
        let todayLines = content.components(separatedBy: "\n")
            .filter { $0.hasPrefix(today) && !$0.isEmpty }

        let stats = computeStats(from: todayLines)
        let summary = formatSummary(stats: stats, date: today)

        try? summary.write(to: summaryFile, atomically: true, encoding: .utf8)
    }

    struct DayStats {
        var appMinutes: [(String, Int)] = []
        var urlVisits: [(String, Int)] = []
        var wakeCount: Int = 0
        var switchCount: Int = 0
        var longestFocusMinutes: Int = 0
    }

    private func computeStats(from lines: [String]) -> DayStats {
        var stats = DayStats()
        var currentApp: String?
        var currentAppStart: String?
        var focusStretch: TimeInterval = 0

        for line in lines {
            let parts = line.components(separatedBy: " ")
            guard parts.count >= 2 else { continue }

            let timestamp = parts[0]
            let eventType = parts[1]

            switch eventType {
            case "WAKE":
                stats.wakeCount += 1

            case "APP_FOCUS":
                if let prevApp = currentApp, let prevStart = currentAppStart {
                    let minutes = minutesBetween(prevStart, timestamp)
                    if let idx = stats.appMinutes.firstIndex(where: { $0.0 == prevApp }) {
                        stats.appMinutes[idx].1 += minutes
                    } else {
                        stats.appMinutes.append((prevApp, minutes))
                    }
                    focusStretch += Double(minutes) * 60
                }

                let appName = extractQuotedString(from: line) ?? parts.dropFirst(2).last ?? "Unknown"
                if appName != currentApp {
                    stats.switchCount += 1
                    stats.longestFocusMinutes = max(stats.longestFocusMinutes, Int(focusStretch / 60))
                    focusStretch = 0
                }

                currentApp = appName
                currentAppStart = timestamp

            case "URL_CHANGE":
                let url = parts.count > 2 ? parts[2] : "unknown"
                let domain = extractDomain(from: url)
                if let idx = stats.urlVisits.firstIndex(where: { $0.0 == domain }) {
                    stats.urlVisits[idx].1 += 1
                } else {
                    stats.urlVisits.append((domain, 1))
                }

            default:
                break
            }
        }

        stats.appMinutes.sort { $0.1 > $1.1 }
        stats.urlVisits.sort { $0.1 > $1.1 }

        return stats
    }

    private func formatSummary(stats: DayStats, date: String) -> String {
        var lines: [String] = []
        lines.append("# Today (\(date))")
        lines.append("- Sessions: \(stats.wakeCount)")

        if !stats.appMinutes.isEmpty {
            let appSummary = stats.appMinutes.prefix(5).map { "\($0.0) (\($0.1)m)" }.joined(separator: ", ")
            lines.append("- Top apps: \(appSummary)")
        }

        lines.append("- App switches: \(stats.switchCount)")

        if stats.longestFocusMinutes > 0 {
            lines.append("- Longest focused stretch: \(stats.longestFocusMinutes) minutes")
        }

        if !stats.urlVisits.isEmpty {
            let urlSummary = stats.urlVisits.prefix(5).map { "\($0.0) (\($0.1)x)" }.joined(separator: ", ")
            lines.append("- Top URLs: \(urlSummary)")
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private func minutesBetween(_ t1: String, _ t2: String) -> Int {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        df.locale = Locale(identifier: "en_US_POSIX")
        guard let d1 = df.date(from: t1), let d2 = df.date(from: t2) else { return 0 }
        return max(0, Int(d2.timeIntervalSince(d1) / 60))
    }

    private func extractDomain(from url: String) -> String {
        var s = url
        if s.hasPrefix("https://") { s = String(s.dropFirst(8)) }
        if s.hasPrefix("http://") { s = String(s.dropFirst(7)) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        return s
    }

    private func extractQuotedString(from line: String) -> String? {
        guard let start = line.firstIndex(of: "\"") else { return nil }
        let after = line[line.index(after: start)...]
        guard let end = after.firstIndex(of: "\"") else { return nil }
        return String(after[..<end])
    }
}
