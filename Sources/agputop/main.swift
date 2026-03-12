import Foundation

// MARK: - Main

let monitor = GPUMonitor()
let ui = TerminalUI()

// Setup terminal
ui.setup()

// Handle Ctrl+C and q key
var running = true

// Raw mode for key input
func enableRawMode() {
    var term = termios()
    tcgetattr(STDIN_FILENO, &term)
    term.c_lflag &= ~tcflag_t(ICANON | ECHO)
    term.c_cc.16 = 0  // VMIN
    term.c_cc.17 = 0  // VTIME
    tcsetattr(STDIN_FILENO, TCSANOW, &term)
}

func disableRawMode() {
    var term = termios()
    tcgetattr(STDIN_FILENO, &term)
    term.c_lflag |= tcflag_t(ICANON | ECHO)
    tcsetattr(STDIN_FILENO, TCSANOW, &term)
}

signal(SIGINT) { _ in
    running = false
}

signal(SIGTERM) { _ in
    running = false
}

// Start monitoring
monitor.start(interval: 1000) { metrics in
    ui.render(
        metrics: metrics,
        gpuHistory: monitor.gpuHistory.samples,
        powerHistory: monitor.powerHistory.samples
    )
}

// Key input loop (non-blocking)
enableRawMode()

let inputHandle = FileHandle.standardInput
inputHandle.waitForDataInBackgroundAndNotify()

var inputObserver: NSObjectProtocol?
inputObserver = NotificationCenter.default.addObserver(
    forName: .NSFileHandleDataAvailable,
    object: inputHandle,
    queue: nil
) { _ in
    let data = inputHandle.availableData
    if let str = String(data: data, encoding: .utf8), str.lowercased().contains("q") {
        running = false
    } else {
        inputHandle.waitForDataInBackgroundAndNotify()
    }
}

// Run loop
let runLoop = RunLoop.main
while running {
    runLoop.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
}

// Cleanup
if let obs = inputObserver {
    NotificationCenter.default.removeObserver(obs)
}
disableRawMode()
monitor.stop()
ui.teardown()

// Clear and show goodbye
print("\n\(ANSI.reset)  agputop exited.\n")
