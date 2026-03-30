import Foundation

enum AppEvent {
    case appFocus(bundleId: String, appName: String)
    case urlChange(url: String, title: String)
    case wake
    case idleStart
    case idleEnd
}

class EventInjector {
    private let watchListManager: WatchListManager
    private var buffer: [BufferedEvent] = []
    private var lastAppFocusTime: Date = Date()
    private var lastAppBundleId: String?
    private let longFocusThreshold: TimeInterval = 20 * 60

    struct BufferedEvent {
        let event: AppEvent
        let timestamp: Date
    }

    init(watchListManager: WatchListManager) {
        self.watchListManager = watchListManager
    }

    /// Process an event. Returns an immediate injection string, or nil if the event is buffered.
    @discardableResult
    func processEvent(_ event: AppEvent) -> String? {
        let now = Date()

        switch event {
        case .wake:
            return formatImmediate("user woke/unlocked computer")

        case .urlChange(let url, let title):
            if watchListManager.isWatched(url: url) {
                return formatImmediate("user just opened \(url) (\(title))")
            }
            buffer.append(BufferedEvent(event: event, timestamp: now))
            return nil

        case .appFocus(let bundleId, let appName):
            let elapsed = now.timeIntervalSince(lastAppFocusTime)
            let breakingFocus = elapsed >= longFocusThreshold && lastAppBundleId != nil && bundleId != lastAppBundleId

            lastAppFocusTime = now
            lastAppBundleId = bundleId

            if watchListManager.isWatched(appBundleId: bundleId) {
                return formatImmediate("user just switched to \(appName) (\(bundleId))")
            }

            if breakingFocus {
                return formatImmediate("user switched to \(appName) after \(Int(elapsed / 60))min focused stretch")
            }

            buffer.append(BufferedEvent(event: event, timestamp: now))
            return nil

        case .idleStart, .idleEnd:
            buffer.append(BufferedEvent(event: event, timestamp: now))
            return nil
        }
    }

    /// Produce a 60-second digest from buffered events. Returns nil if nothing meaningful to report.
    func produceDigest() -> String? {
        guard !buffer.isEmpty else { return nil }

        // Skip if nothing interesting happened (single app, no URL changes)
        let hasURLChange = buffer.contains { if case .urlChange = $0.event { return true }; return false }
        let appSwitches = buffer.filter { if case .appFocus = $0.event { return true }; return false }.count
        if !hasURLChange && appSwitches <= 1 {
            buffer.removeAll()
            return nil
        }

        var appTimes: [(String, TimeInterval)] = []
        var switchCount = 0

        for (i, buffered) in buffer.enumerated() {
            switch buffered.event {
            case .appFocus(_, let appName):
                switchCount += 1
                let duration: TimeInterval
                if i + 1 < buffer.count {
                    duration = buffer[i + 1].timestamp.timeIntervalSince(buffered.timestamp)
                } else {
                    duration = Date().timeIntervalSince(buffered.timestamp)
                }
                appTimes.append((appName, duration))
            case .urlChange(let url, _):
                appTimes.append((url, 0))
            default:
                break
            }
        }

        var merged: [String: TimeInterval] = [:]
        for (app, time) in appTimes {
            merged[app, default: 0] += time
        }

        let summary = merged.sorted { $0.value > $1.value }
            .map { "\($0.key)(\(Int($0.value))s)" }
            .joined(separator: " ")

        buffer.removeAll()

        return "[60s: \(summary) | switches: \(switchCount)]\n"
    }

    private func formatImmediate(_ message: String) -> String {
        "[system: \(message) — note: user is in another app and can't see this window. Run `curl -s localhost:9999/engage` to bring it forward if you'd like to talk to them.]\n"
    }
}
