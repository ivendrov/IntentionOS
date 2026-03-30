import Foundation

// Swift marks fork() as unavailable, but we need it for PTY child processes.
// Use @_silgen_name to call the raw libc fork() directly.
@_silgen_name("fork")
func _fork() -> Int32

protocol PTYManagerDelegate: AnyObject {
    func ptyManager(_ manager: PTYManager, didReceiveOutput data: Data)
    func ptyManagerDidExit(_ manager: PTYManager, status: Int32)
}

class PTYManager {
    weak var delegate: PTYManagerDelegate?

    private var childPID: pid_t = 0
    private var masterFD: Int32 = -1
    private var readSource: DispatchSourceRead?
    private let readQueue = DispatchQueue(label: "com.intention-os.pty-read")

    var isRunning: Bool { childPID > 0 }

    func spawn(workingDirectory: String = Paths.intentionOSDir.path) -> Bool {
        var masterFD: Int32 = 0
        var slaveFD: Int32 = 0

        guard openpty(&masterFD, &slaveFD, nil, nil, nil) == 0 else {
            print("ERROR: openpty failed")
            return false
        }

        self.masterFD = masterFD

        let pid = _fork()
        if pid == 0 {
            // Child process
            close(masterFD)
            setsid()

            ioctl(slaveFD, TIOCSCTTY, 0)
            dup2(slaveFD, STDIN_FILENO)
            dup2(slaveFD, STDOUT_FILENO)
            dup2(slaveFD, STDERR_FILENO)
            if slaveFD > STDERR_FILENO { close(slaveFD) }

            chdir(workingDirectory)

            setenv("TERM", "xterm-256color", 1)
            setenv("COLUMNS", "120", 1)
            setenv("LINES", "40", 1)
            unsetenv("CLAUDECODE")

            let claudePath = findClaude()

            let args = [
                claudePath,
                "--continue",
                "--dangerously-skip-permissions"
            ]

            let cArgs = args.map { strdup($0) } + [nil]
            execvp(claudePath, cArgs)

            perror("execvp failed")
            _exit(1)
        } else if pid > 0 {
            close(slaveFD)
            self.childPID = pid
            startReading()
            monitorChild()
            return true
        } else {
            print("ERROR: fork failed")
            close(masterFD)
            close(slaveFD)
            return false
        }
    }

    func write(_ string: String) {
        guard masterFD >= 0, let data = string.data(using: .utf8) else { return }
        data.withUnsafeBytes { buffer in
            guard let ptr = buffer.baseAddress else { return }
            Darwin.write(masterFD, ptr, buffer.count)
        }
    }

    func terminate() {
        if childPID > 0 {
            kill(childPID, SIGTERM)
        }
        cleanup()
    }

    func resize(columns: UInt16, rows: UInt16) {
        guard masterFD >= 0 else { return }
        var winSize = winsize(ws_row: rows, ws_col: columns, ws_xpixel: 0, ws_ypixel: 0)
        ioctl(masterFD, TIOCSWINSZ, &winSize)
    }

    private func startReading() {
        guard masterFD >= 0 else { return }

        let source = DispatchSource.makeReadSource(fileDescriptor: masterFD, queue: readQueue)
        source.setEventHandler { [weak self] in
            guard let self = self else { return }
            var buffer = [UInt8](repeating: 0, count: 4096)
            let bytesRead = read(self.masterFD, &buffer, buffer.count)
            if bytesRead > 0 {
                let data = Data(buffer[0..<bytesRead])
                DispatchQueue.main.async {
                    self.delegate?.ptyManager(self, didReceiveOutput: data)
                }
            }
        }
        source.setCancelHandler { [weak self] in
            self?.cleanup()
        }
        source.resume()
        self.readSource = source
    }

    private func monitorChild() {
        DispatchQueue.global().async { [weak self] in
            guard let self = self else { return }
            var status: Int32 = 0
            waitpid(self.childPID, &status, 0)
            DispatchQueue.main.async {
                self.delegate?.ptyManagerDidExit(self, status: status)
                self.cleanup()
            }
        }
    }

    private func cleanup() {
        readSource?.cancel()
        readSource = nil
        if masterFD >= 0 {
            close(masterFD)
            masterFD = -1
        }
        childPID = 0
    }

    private func findClaude() -> String {
        let candidates = [
            "/Users/ivan/.local/bin/claude",
            "/usr/local/bin/claude",
            "/opt/homebrew/bin/claude"
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return "claude"
    }
}
