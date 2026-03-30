import Foundation

class WatchListManager {
    private let watchFile: URL
    private(set) var entries: [String] = []

    init(watchFile: URL = Paths.watchList) {
        self.watchFile = watchFile
        reload()
    }

    func reload() {
        guard let content = try? String(contentsOf: watchFile, encoding: .utf8) else {
            entries = []
            return
        }
        entries = content.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    func isWatched(url: String) -> Bool {
        let normalized = normalizeURL(url)
        return entries.contains { entry in
            // Skip entries that look like bundle IDs (for URL matching)
            if looksLikeBundleId(entry) { return false }
            return normalized.hasPrefix(entry) || normalized.contains(entry)
        }
    }

    func isWatched(appBundleId: String) -> Bool {
        entries.contains { $0 == appBundleId }
    }

    private func normalizeURL(_ url: String) -> String {
        var s = url
        if s.hasPrefix("https://") { s = String(s.dropFirst(8)) }
        if s.hasPrefix("http://") { s = String(s.dropFirst(7)) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        return s
    }

    private func looksLikeBundleId(_ entry: String) -> Bool {
        // Bundle IDs have dots but no slashes, and typically 3+ segments: com.apple.Safari
        entry.contains(".") && !entry.contains("/") && entry.components(separatedBy: ".").count >= 3
    }
}
