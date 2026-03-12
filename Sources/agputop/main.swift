import Foundation

// MARK: - CLI Arguments

struct CLIArgs {
    var intervalMs: Int  = 1000
    var jsonMode:   Bool = false
}

func parseArgs() -> CLIArgs {
    var a = CLIArgs()
    let argv = CommandLine.arguments
    var i = 1
    while i < argv.count {
        switch argv[i] {
        case "--interval", "-i":
            if i + 1 < argv.count, let v = Double(argv[i + 1]) {
                a.intervalMs = max(100, Int(v * 1000))
                i += 1
            }
        case "--json":
            a.jsonMode = true
        case "--help", "-h":
            print("""
            agputop \u{2014} Apple Silicon GPU & CPU Monitor

            Usage: agputop [options]

              --interval, -i <sec>   Update interval in seconds (default: 1)
              --json                 Stream metrics as JSON (one object per interval)
              --help, -h             Show this help
              --version              Print version
            """)
            exit(0)
        case "--version":
            print("agputop 0.1.1")
            exit(0)
        default:
            fputs("Unknown argument: \(argv[i])\n", stderr)
        }
        i += 1
    }
    return a
}

func emitJSON(metrics: GPUMetrics, sysInfo: SystemInfo) {
    let iso = ISO8601DateFormatter()
    let dict: [String: Any] = [
        "timestamp":        iso.string(from: metrics.timestamp),
        "gpu": [
            "utilization_pct": (metrics.gpuUtilization  * 10).rounded() / 10,
            "frequency_mhz":   metrics.gpuFrequency,
            "power_w":         (metrics.gpuPower        * 100).rounded() / 100
        ],
        "cpu": [
            "utilization_pct": (metrics.cpuUtilization  * 10).rounded() / 10,
            "power_w":         (metrics.cpuPower        * 100).rounded() / 100
        ],
        "ane":     ["power_w": (metrics.anePower     * 100).rounded() / 100],
        "package": ["power_w": (metrics.packagePower * 100).rounded() / 100],
        "thermal_pressure": metrics.thermalPressure,
        "system": [
            "chip":      sysInfo.chipName,
            "cpu_cores": sysInfo.cpuCores,
            "gpu_cores": sysInfo.gpuCores,
            "memory_gb": sysInfo.memoryGB
        ]
    ]
    if let data = try? JSONSerialization.data(withJSONObject: dict,
                                              options: [.prettyPrinted, .sortedKeys]),
       let str = String(data: data, encoding: .utf8) {
        print(str)
        fflush(stdout)
    }
}

// MARK: - Raw mode

func enableRawMode() {
    var t = termios()
    tcgetattr(STDIN_FILENO, &t)
    t.c_lflag &= ~tcflag_t(ICANON | ECHO)
    t.c_cc.16 = 0  // VMIN
    t.c_cc.17 = 0  // VTIME
    tcsetattr(STDIN_FILENO, TCSANOW, &t)
}

func disableRawMode() {
    var t = termios()
    tcgetattr(STDIN_FILENO, &t)
    t.c_lflag |= tcflag_t(ICANON | ECHO)
    tcsetattr(STDIN_FILENO, TCSANOW, &t)
}

// MARK: - Main

let cliArgs = parseArgs()
let sysInfo = SystemInfo.load()
let monitor = GPUMonitor()
let ui      = TerminalUI()
var running = true

signal(SIGINT)  { _ in running = false }
signal(SIGTERM) { _ in running = false }

if !cliArgs.jsonMode { ui.setup() }

monitor.start(interval: cliArgs.intervalMs) { metrics in
    if cliArgs.jsonMode {
        emitJSON(metrics: metrics, sysInfo: sysInfo)
        running = false   // single sample → exit
    } else {
        ui.render(
            metrics:      metrics,
            gpuHistory:   monitor.gpuHistory.samples,
            powerHistory: monitor.powerHistory.samples,
            cpuHistory:   monitor.cpuHistory.samples,
            sysInfo:      sysInfo
        )
    }
}

var inputObserver: NSObjectProtocol?
if !cliArgs.jsonMode {
    enableRawMode()
    let inputHandle = FileHandle.standardInput
    inputHandle.waitForDataInBackgroundAndNotify()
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
}

let runLoop = RunLoop.main
while running {
    runLoop.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
}

if let obs = inputObserver { NotificationCenter.default.removeObserver(obs) }
if !cliArgs.jsonMode { disableRawMode() }
monitor.stop()
if !cliArgs.jsonMode { ui.teardown() }


// Clear and show goodbye
if !cliArgs.jsonMode {
    print("\n\(ANSI.reset)  agputop exited.\n")
}
