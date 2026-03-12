import Foundation

// MARK: - ANSI Codes

struct ANSI {
    static let reset       = "\u{1B}[0m"
    static let bold        = "\u{1B}[1m"
    static let dim         = "\u{1B}[2m"
    static let clearScreen = "\u{1B}[2J"
    static let home        = "\u{1B}[H"
    static let hideCursor  = "\u{1B}[?25l"
    static let showCursor  = "\u{1B}[?25h"
    
    // 256-color foreground
    static func fg(_ code: Int) -> String { "\u{1B}[38;5;\(code)m" }
    // 256-color background
    static func bg(_ code: Int) -> String { "\u{1B}[48;5;\(code)m" }
    // True color
    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> String { "\u{1B}[38;2;\(r);\(g);\(b)m" }
    static func bgRgb(_ r: Int, _ g: Int, _ b: Int) -> String { "\u{1B}[48;2;\(r);\(g);\(b)m" }
    
    static func move(_ row: Int, _ col: Int) -> String { "\u{1B}[\(row);\(col)H" }
}

// MARK: - Color Palette (Apple-inspired)

struct Color {
    static let bg          = ANSI.bgRgb(15, 15, 20)
    static let panelBg     = ANSI.bgRgb(25, 25, 35)
    static let border      = ANSI.rgb(60, 60, 80)
    static let title       = ANSI.rgb(255, 255, 255) + ANSI.bold
    static let subtitle    = ANSI.rgb(160, 160, 180)
    static let accent      = ANSI.rgb(100, 200, 255)   // Blue
    static let green       = ANSI.rgb(50, 215, 75)
    static let yellow      = ANSI.rgb(255, 214, 10)
    static let orange      = ANSI.rgb(255, 149, 0)
    static let red         = ANSI.rgb(255, 69, 58)
    static let purple      = ANSI.rgb(191, 90, 242)
    static let dimText     = ANSI.rgb(80, 80, 100)
    
    static func forPercent(_ pct: Double) -> String {
        switch pct {
        case ..<30:  return green
        case ..<60:  return accent
        case ..<80:  return yellow
        case ..<90:  return orange
        default:     return red
        }
    }
}

// MARK: - Terminal UI

class TerminalUI {
    private var lastLines = 0

    // Bar characters
    private let barFull  = "█"
    private let barEmpty = "░"
    private let barThin  = "▓"

    // Box drawing
    private let tl = "╭", tr = "╮"
    private let bl = "╰", br = "╯"
    private let h  = "─", v  = "│"
    private let ml = "├", mr = "┤"

    // Read current terminal column count (fallback: 80)
    private func terminalWidth() -> Int {
        var ws = winsize()
        if ioctl(STDOUT_FILENO, UInt(TIOCGWINSZ), &ws) == 0, ws.ws_col > 0 {
            return Int(ws.ws_col)
        }
        return 80
    }

    func render(metrics: GPUMetrics, gpuHistory: [Double], powerHistory: [Double], cpuHistory: [Double], sysInfo: SystemInfo) {
        let cols = terminalWidth()
        var out = ""

        out += ANSI.home

        out += renderHeader(sysInfo, width: cols)
        out += "\n"
        out += renderGPUGauge(metrics, width: cols)
        out += "\n"
        out += renderCPUGauge(metrics, width: cols)
        out += "\n"
        out += renderMetricsRow(metrics)
        out += "\n"

        out += renderSparkline(title: "GPU Utilization (60s)", data: gpuHistory,
                               color: Color.accent,  unit: "%", maxValue: 100, width: cols)
        out += "\n"
        out += renderSparkline(title: "GPU Power (60s)", data: powerHistory,
                               color: Color.purple,  unit: "W", maxValue: 20,  width: cols)
        out += "\n"
        out += renderSparkline(title: "CPU Utilization (60s)", data: cpuHistory,
                               color: Color.green,   unit: "%", maxValue: 100, width: cols)
        out += "\n"

        out += renderPowerBreakdown(metrics, width: cols)
        out += "\n"
        out += renderFooter(metrics, width: cols)

        print(out, terminator: "")
        fflush(stdout)
    }

    private func renderHeader(_ sysInfo: SystemInfo, width: Int) -> String {
        let gpuStr = sysInfo.gpuCores > 0 ? " · \(sysInfo.gpuCores)-Core GPU" : ""
        let chip   = "\(sysInfo.chipName)\(gpuStr) · \(sysInfo.memoryGB)GB RAM"
        let title  = "  agputop - Apple Silicon GPU Monitor"

        var s = ""
        s += ANSI.bold + Color.accent + title + ANSI.reset
        s += "  "
        s += Color.dimText + chip + ANSI.reset
        s += "\n"
        s += Color.border + String(repeating: "─", count: width) + ANSI.reset
        return s
    }

    // MARK: - GPU Gauge (large bar)
    private func renderGPUGauge(_ m: GPUMetrics, width: Int) -> String {
        // [ XX ] + 2-space indent + "[ " + " ]  NNN MHz"
        let barWidth = max(10, width - 16)
        let pct      = m.gpuUtilization
        let filled   = Int(Double(barWidth) * pct / 100)
        let color    = Color.forPercent(pct)

        var s = "\n"
        s += "  " + ANSI.bold + Color.title + "GPU ACTIVE" + ANSI.reset + "\n\n"
        let pctStr = String(format: "%5.1f%%", pct)
        s += "  " + ANSI.bold + color + bigDigits(pctStr) + ANSI.reset + "\n"

        s += "\n  "
        s += Color.border + "[ " + ANSI.reset
        s += color
        for i in 0..<barWidth {
            if i < filled {
                s += (i == filled - 1 && filled < barWidth) ? barThin : barFull
            } else {
                s += Color.dimText + barEmpty + ANSI.reset + color
            }
        }
        s += Color.border + " ]" + ANSI.reset
        s += "  " + Color.subtitle + String(format: "%.0f MHz", m.gpuFrequency) + ANSI.reset
        s += "\n"
        return s
    }

    // MARK: - CPU Gauge (compact bar)
    private func renderCPUGauge(_ m: GPUMetrics, width: Int) -> String {
        let barWidth = max(10, width - 16)
        let pct      = m.cpuUtilization
        let filled   = Int(Double(barWidth) * pct / 100)
        let color    = Color.forPercent(pct)

        var s = "  " + ANSI.bold + Color.title + "CPU ACTIVE" + ANSI.reset
        s += "   " + ANSI.bold + color + String(format: "%.1f%%", pct) + ANSI.reset + "\n"
        s += "  " + Color.border + "[ " + ANSI.reset + color
        for i in 0..<barWidth {
            if i < filled {
                s += (i == filled - 1 && filled < barWidth) ? barThin : barFull
            } else {
                s += Color.dimText + barEmpty + ANSI.reset + color
            }
        }
        s += Color.border + " ]" + ANSI.reset + "\n"
        return s
    }

    // MARK: - Metrics row
    private func renderMetricsRow(_ m: GPUMetrics) -> String {
        let thermal = thermalString(m.thermalPressure)

        let cells: [(String, String, String)] = [
            ("GPU Power",   String(format: "%.2f W",  m.gpuPower),    Color.purple),
            ("CPU Power",   String(format: "%.2f W",  m.cpuPower),    Color.green),
            ("ANE Power",   String(format: "%.2f W",  m.anePower),    Color.yellow),
            ("Package",     String(format: "%.2f W",  m.packagePower),Color.orange),
            ("Thermal",     thermal.0,                                  thermal.1),
        ]

        var s = "  "
        for (label, value, color) in cells {
            s += Color.dimText + label + ": " + ANSI.reset
            s += color + ANSI.bold + value + ANSI.reset
            s += "   "
        }
        s += "\n"
        return s
    }

    // MARK: - Sparkline
    private func renderSparkline(title: String, data: [Double], color: String,
                                  unit: String, maxValue: Double, width: Int) -> String {
        // 2-space indent + 5-char y-label + chart + newline
        let labelW   = 6   // "100%  " or " 20W  "
        let chartWidth  = max(5, width - 2 - labelW)
        let chartHeight = 7

        var s = "\n"
        s += "  " + Color.subtitle + title + ANSI.reset

        let peak = data.max() ?? 0
        let avg  = data.isEmpty ? 0 : data.reduce(0, +) / Double(data.count)
        s += Color.dimText + String(format: "   Peak: %.1f%@  Avg: %.1f%@", peak, unit, avg, unit) + ANSI.reset
        s += "\n"

        if data.isEmpty {
            s += "  " + Color.dimText + String(repeating: "·", count: chartWidth) + ANSI.reset + "\n"
            return s
        }

        var grid = Array(repeating: Array(repeating: false, count: chartWidth), count: chartHeight)
        let samples = data.suffix(chartWidth)
        let startX  = chartWidth - samples.count

        for (i, val) in samples.enumerated() {
            let x    = startX + i
            let norm = min(1.0, max(0.0, val / maxValue))
            let y    = chartHeight - 1 - Int(norm * Double(chartHeight - 1))
            if x >= 0 && x < chartWidth && y >= 0 && y < chartHeight {
                grid[y][x] = true
                for fy in (y+1)..<chartHeight { grid[fy][x] = true }
            }
        }

        for row in 0..<chartHeight {
            s += "  "
            if row == 0 {
                s += Color.dimText + String(format: "%3.0f%@ ", maxValue,     unit) + ANSI.reset
            } else if row == chartHeight / 2 {
                s += Color.dimText + String(format: "%3.0f%@ ", maxValue / 2, unit) + ANSI.reset
            } else if row == chartHeight - 1 {
                s += Color.dimText + "  0\(unit) " + ANSI.reset
            } else {
                s += String(repeating: " ", count: labelW)
            }
            for col in 0..<chartWidth {
                if grid[row][col] {
                    let intensity = 1.0 - Double(row) / Double(chartHeight)
                    s += color + (intensity > 0.5 ? "█" : "▓") + ANSI.reset
                } else {
                    s += Color.dimText + "·" + ANSI.reset
                }
            }
            s += "\n"
        }
        s += "  " + String(repeating: " ", count: labelW)
        s += Color.dimText + String(repeating: "─", count: chartWidth) + ANSI.reset + "\n"
        return s
    }

    // MARK: - Power breakdown bars
    private func renderPowerBreakdown(_ m: GPUMetrics, width: Int) -> String {
        // 2-space indent + 4-char label + barW + "  N.NN W"
        let barW = max(10, width - 18)
        let maxW = max(m.packagePower, 25.0)
        var s = "  " + Color.subtitle + "Power Breakdown\n" + ANSI.reset

        let items: [(String, Double, String)] = [
            ("CPU", m.cpuPower,  Color.green),
            ("GPU", m.gpuPower,  Color.purple),
            ("ANE", m.anePower,  Color.yellow),
        ]
        for (label, watts, color) in items {
            let filled = Int(Double(barW) * (watts / maxW))
            s += "  " + Color.dimText + String(format: "%-4@", label) + ANSI.reset
            s += color  + String(repeating: "█", count: max(0, filled))        + ANSI.reset
            s += Color.dimText + String(repeating: "░", count: max(0, barW - filled)) + ANSI.reset
            s += "  " + color + String(format: "%.2f W", watts) + ANSI.reset + "\n"
        }
        return s
    }

    // MARK: - Footer
    private func renderFooter(_ m: GPUMetrics, width: Int) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let time = formatter.string(from: m.timestamp)

        var s = Color.border + String(repeating: "─", count: width) + ANSI.reset + "\n"
        s += Color.dimText + "  Updated: \(time)"
        s += "   Press " + ANSI.bold + "q" + ANSI.reset + Color.dimText + " to quit   "
        s += "Powered by IOKit + powermetrics" + ANSI.reset
        return s
    }

    // MARK: - Thermal
    private func thermalString(_ t: String) -> (String, String) {
        switch t.lowercased() {
        case "nominal":  return ("● Nominal",  Color.green)
        case "moderate": return ("◆ Moderate", Color.yellow)
        case "heavy":    return ("▲ Heavy",    Color.orange)
        case "critical": return ("✖ Critical", Color.red)
        default:         return ("● \(t)",     Color.green)
        }
    }

    // MARK: - Big digits (simplified)
    private func bigDigits(_ str: String) -> String {
        // Return bold large text using double-width trick via bold
        return str
    }
    
    // MARK: - Init/Deinit
    func setup() {
        print(ANSI.hideCursor, terminator: "")
        print(ANSI.clearScreen, terminator: "")
        fflush(stdout)
    }
    
    func teardown() {
        print(ANSI.showCursor, terminator: "")
        print(ANSI.reset, terminator: "")
        fflush(stdout)
    }
}
