# AGENTS.md — agputop

This file describes the repository structure, conventions, and contribution
guidelines for AI coding agents (GitHub Copilot, Cursor, Codex, Claude, etc.).

---

## Project overview

`agputop` is a terminal-based, real-time GPU and CPU monitor for Apple Silicon
Macs. It is a pure Swift command-line tool with no external dependencies.

**Binary name:** `agputop`  
**Language:** Swift 5.9+  
**Platform:** macOS 13+ / Apple Silicon only  
**Build system:** Swift Package Manager (`Package.swift`)

---

## Repository layout

```
agputop/
├── Package.swift                  # SPM manifest — single executable target
├── build.sh                       # Convenience wrapper: swift build -c release
├── install.sh                     # Installs binary + sudoers entry
├── README.md                      # Public-facing documentation
├── AGENTS.md                      # This file
├── .gitignore
├── docs/
│   └── screenshots/               # PNG screenshots referenced in README.md
│       ├── main.png
│       ├── high_gpu_load.png
│       └── json_output.png
└── Sources/
    └── agputop/
        ├── main.swift             # Entry point: CLI arg parsing, run loop
        ├── GPUMonitor.swift       # Data layer: metrics model, powermetrics process, SystemInfo
        └── TerminalUI.swift       # Presentation layer: ANSI rendering
```

---

## Architecture

### Data flow

```
powermetrics (subprocess)
    │  plist output over stdout pipe
    ▼
GPUMonitor.processOutput()         # buffers raw text, splits on </plist>
    │
GPUMonitor.parseMetrics()          # maps plist keys → GPUMetrics struct
    │
MetricsHistory.add()               # ring buffer, max 60 samples
    │
updateHandler closure (main queue)
    │
TerminalUI.render()                # builds ANSI string, writes to stdout
```

### Key types

| Type | File | Role |
|------|------|------|
| `GPUMetrics` | GPUMonitor.swift | Value type carrying one sample |
| `MetricsHistory` | GPUMonitor.swift | 60-sample ring buffer |
| `SystemInfo` | GPUMonitor.swift | Static chip/RAM/GPU-core info read once at startup |
| `GPUMonitor` | GPUMonitor.swift | Manages `powermetrics` subprocess and history |
| `TerminalUI` | TerminalUI.swift | Stateless ANSI renderer |
| `CLIArgs` | main.swift | Parsed command-line arguments |

---

## GPUMetrics fields

```swift
struct GPUMetrics {
    var gpuUtilization: Double   // 0-100 %  (derived: 1 - idle_ratio)
    var gpuFrequency:   Double   // MHz      (freq_hz from plist, already MHz)
    var gpuPower:       Double   // Watts    (gpu_power / 1000)
    var cpuUtilization: Double   // 0-100 %  (avg 1 - idle_ratio across all cores)
    var cpuPower:       Double   // Watts
    var anePower:       Double   // Watts
    var packagePower:   Double   // Watts    (combined_power / 1000)
    var gpuActiveResidency: Double
    var thermalPressure: String  // "Nominal" | "Moderate" | "Heavy" | "Critical"
    var timestamp: Date
}
```

---

## powermetrics plist structure (relevant keys)

```
root
├── gpu
│   ├── idle_ratio        Double   0.0–1.0  (active = 1 - idle_ratio)
│   └── freq_hz           Double   MHz (name is misleading — value is in MHz)
├── processor
│   ├── clusters[]
│   │   └── cpus[]
│   │       └── idle_ratio  Double   per logical core
│   ├── cpu_power         Double   mW
│   ├── gpu_power         Double   mW
│   ├── ane_power         Double   mW
│   └── combined_power    Double   mW  (NOT "package_power")
└── thermal_pressure      String   "Nominal" | "Moderate" | "Heavy" | "Critical"
```

> **Important:** `combined_power` is the correct key for total SoC power,
> not `package_power` (which does not exist in the plist).

---

## CLI interface

```
agputop [--interval|-i <seconds>] [--json] [--help] [--version]
```

| Flag | Type | Default | Description |
|------|------|---------|-------------|
| `--interval`, `-i` | Double | `1` | Sampling interval in seconds (min 0.1) |
| `--json` | Bool flag | off | Stream one JSON object per sample to stdout |
| `--help`, `-h` | — | — | Print usage and exit 0 |
| `--version` | — | — | Print version and exit 0 |

In `--json` mode the TUI is not started; the binary writes line-delimited JSON
to stdout indefinitely until SIGINT/SIGTERM.

---

## Permissions model

`powermetrics` requires root. The binary handles this in order of priority:

1. **Already root** (`getuid() == 0`): calls `/usr/bin/powermetrics` directly.
2. **sudoers entry present** (`/etc/sudoers.d/agputop`): calls
   `sudo -n /usr/bin/powermetrics` — succeeds without a password prompt.
3. **Neither**: `sudo -n` exits non-zero → `terminationHandler` fires →
   `startSimulation()` provides realistic simulated data.

Never prompt interactively for a password; use `sudo -n` (non-interactive).

---

## Coding conventions

- **No external dependencies.** SPM manifest must stay dependency-free.
- **No force-unwrap** (`!`) except where provably safe (e.g., `updateHandler!`
  called only after it was set).
- Colors and ANSI codes live in `TerminalUI.swift` (`Color`, `ANSI` structs).
- All GPU/CPU math happens in `GPUMonitor.parseMetrics()` — keep `TerminalUI`
  purely presentational.
- `MetricsHistory` is the only mutable shared state; always mutate on main queue.
- New samplers should be added to the `--samplers` argument list in
  `GPUMonitor.start()` and parsed in `parseMetrics()`.

---

## Adding a new metric (step-by-step)

1. Add a field to `GPUMetrics` (and update `GPUMetrics.empty`).
2. Parse the value in `GPUMonitor.parseMetrics()` from the plist dict.
3. Pass it through the `updateHandler` closure (no changes needed there).
4. Add a `MetricsHistory` property to `GPUMonitor` if history is needed.
5. Update `TerminalUI.render()` and the relevant `render*()` helper.
6. Add the field to `emitJSON()` in `main.swift`.
7. Build: `./build.sh` — no warnings allowed.

---

## Build & test

```bash
# Debug build
swift build

# Release build
./build.sh

# Run without real hardware (simulation mode)
.build/release/agputop

# Run with real metrics
sudo .build/release/agputop
# or (after install.sh):
agputop

# JSON smoke test
agputop --json | head -1 | python3 -m json.tool
```

There is no automated test suite. Run the binary and verify:
- Header shows correct chip / GPU-core / RAM values.
- GPU and CPU gauges move under load (e.g., run `stress-ng` or a Metal benchmark).
- `--json` emits valid JSON.
- `q` and `Ctrl-C` both exit cleanly.

---

## What NOT to do

- Do not add Swift packages to `Package.swift`.
- Do not store mutable state in `TerminalUI`.
- Do not use `Thread.sleep` — timing is driven by `powermetrics` output.
- Do not parse `powermetrics` text output — always use `-f plist`.
- Do not assume `gpu.active_ratio` exists in the plist — it does not; use
  `1 - gpu.idle_ratio`.
- Do not divide `freq_hz` by 1 000 000 — the value is already in MHz.
