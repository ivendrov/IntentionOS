import Foundation

enum Paths {
    static let intentionOSDir: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".intention-os")
    }()

    static let eventsLog = intentionOSDir.appendingPathComponent("events.log")
    static let summary = intentionOSDir.appendingPathComponent("summary.md")
    static let watchList = intentionOSDir.appendingPathComponent("watch.txt")
    static let claudeMD = intentionOSDir.appendingPathComponent("CLAUDE.md")

    static func ensureDirectoryExists() {
        let fm = FileManager.default
        let dir = intentionOSDir.path

        if !fm.fileExists(atPath: dir) {
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        }

        if !fm.fileExists(atPath: watchList.path) {
            let defaults = """
            twitter.com
            x.com
            reddit.com
            substack.com
            news.ycombinator.com
            """
            try? defaults.write(to: watchList, atomically: true, encoding: .utf8)
        }

        if !fm.fileExists(atPath: eventsLog.path) {
            fm.createFile(atPath: eventsLog.path, contents: nil)
        }
    }
}
