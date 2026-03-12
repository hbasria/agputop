import Foundation

// MARK: - GPU Metrics Model

struct GPUMetrics {
    var gpuUtilization: Double      // 0-100%
    var gpuFrequency: Double        // MHz
    var gpuPower: Double            // Watts
    var cpuUtilization: Double      // 0-100%
    var cpuPower: Double            // Watts
    var anePower: Double            // Apple Neural Engine Watts
    var packagePower: Double        // Total SoC power
    var gpuActiveResidency: Double  // 0-100%
    var thermalPressure: String     // nominal / moderate / heavy / critical
    var timestamp: Date

    static let empty = GPUMetrics(
        gpuUtilization: 0, gpuFrequency: 0, gpuPower: 0,
        cpuUtilization: 0, cpuPower: 0, anePower: 0, packagePower: 0,
        gpuActiveResidency: 0, thermalPressure: "nominal",
        timestamp: Date()
    )
}

// MARK: - Metrics History

class MetricsHistory {
    private let maxSamples = 60
    private(set) var samples: [Double] = []
    
    func add(_ value: Double) {
        samples.append(value)
        if samples.count > maxSamples {
            samples.removeFirst()
        }
    }
    
    var average: Double {
        guard !samples.isEmpty else { return 0 }
        return samples.reduce(0, +) / Double(samples.count)
    }
    
    var peak: Double { samples.max() ?? 0 }
}

// MARK: - System Info

struct SystemInfo {
    let chipName: String    // e.g. "Apple M3 Pro"
    let cpuCores: Int       // physical cores
    let gpuCores: Int       // GPU cores (0 = unknown)
    let memoryGB: Int       // Unified Memory in GB

    static func load() -> SystemInfo {
        let chip     = sysctl_str("machdep.cpu.brand_string") ?? "Apple Silicon"
        let cores    = sysctl_i32("hw.physicalcpu")
        let memGB    = Int(sysctl_i64("hw.memsize") / (1024 * 1024 * 1024))
        let gpuCores = readGPUCores()
        return SystemInfo(chipName: chip, cpuCores: cores, gpuCores: gpuCores, memoryGB: memGB)
    }

    private static func sysctl_str(_ key: String) -> String? {
        var sz = 0
        guard sysctlbyname(key, nil, &sz, nil, 0) == 0, sz > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: sz)
        guard sysctlbyname(key, &buf, &sz, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    private static func sysctl_i32(_ key: String) -> Int {
        var v: Int32 = 0; var sz = MemoryLayout<Int32>.size
        sysctlbyname(key, &v, &sz, nil, 0); return Int(v)
    }

    private static func sysctl_i64(_ key: String) -> Int64 {
        var v: Int64 = 0; var sz = MemoryLayout<Int64>.size
        sysctlbyname(key, &v, &sz, nil, 0); return v
    }

    // GPU core count via IORegistry (most reliable on Apple Silicon)
    private static func readGPUCores() -> Int {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        proc.arguments = ["-r", "-d", "1", "-c", "AGXAccelerator"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError  = Pipe()
        guard (try? proc.run()) != nil else { return 0 }
        proc.waitUntilExit()
        guard let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(),
                               encoding: .utf8) else { return 0 }
        for line in out.components(separatedBy: "\n") where line.contains("gpu-core-count") {
            let parts = line.components(separatedBy: "=")
            if let n = Int(parts.last?.trimmingCharacters(in: .whitespaces) ?? "") { return n }
        }
        return 0
    }
}

// MARK: - GPU Monitor

class GPUMonitor {
    private var process: Process?
    private var updateHandler: ((GPUMetrics) -> Void)?
    private var outputBuffer = ""
    private let queue = DispatchQueue(label: "gpu.monitor.queue")
    
    private(set) var gpuHistory   = MetricsHistory()
    private(set) var powerHistory  = MetricsHistory()
    private(set) var cpuHistory    = MetricsHistory()
    
    func start(interval: Int = 1000, handler: @escaping (GPUMetrics) -> Void) {
        self.updateHandler = handler

        let proc = Process()
        // If we're already root (sudo agputop), call powermetrics directly.
        // Otherwise try without sudo first; if it fails the catch falls back to simulation.
        if getuid() == 0 {
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/powermetrics")
            proc.arguments = [
                "--samplers", "gpu_power,cpu_power,thermal",
                "-i", "\(interval)",
                "-f", "plist"
            ]
        } else {
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
            proc.arguments = [
                "-n",   // non-interactive: fail if password needed
                "/usr/bin/powermetrics",
                "--samplers", "gpu_power,cpu_power,thermal",
                "-i", "\(interval)",
                "-f", "plist"
            ]
        }
        
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if let str = String(data: data, encoding: .utf8) {
                self?.queue.async {
                    self?.processOutput(str)
                }
            }
        }
        
        self.process = proc

        proc.terminationHandler = { [weak self] p in
            // powermetrics exited (likely permission denied) → fall back to simulation
            if p.terminationStatus != 0 {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.startSimulation(handler: self.updateHandler!)
                }
            }
        }

        do {
            try proc.run()
        } catch {
            startSimulation(handler: handler)
        }
    }
    
    private func processOutput(_ output: String) {
        outputBuffer += output
        
        // powermetrics plist output ends with </plist>
        while let range = outputBuffer.range(of: "</plist>") {
            var chunk = String(outputBuffer[outputBuffer.startIndex...range.upperBound])
            outputBuffer = String(outputBuffer[range.upperBound...])
            
            // Strip any non-XML prefix (sudo banners etc.)
            if let xmlStart = chunk.range(of: "<?xml") {
                chunk = String(chunk[xmlStart.lowerBound...])
            }
            
            if let data = chunk.data(using: .utf8),
               let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                let metrics = parseMetrics(plist)
                DispatchQueue.main.async {
                    self.gpuHistory.add(metrics.gpuUtilization)
                    self.powerHistory.add(metrics.gpuPower)
                    self.cpuHistory.add(metrics.cpuUtilization)
                    self.updateHandler?(metrics)
                }
            }
        }
    }
    
    private func parseMetrics(_ plist: [String: Any]) -> GPUMetrics {
        var gpuUtil   = 0.0
        var gpuFreq   = 0.0
        var gpuPwr    = 0.0
        var cpuUtil   = 0.0
        var cpuPwr    = 0.0
        var anePwr    = 0.0
        var pkgPwr    = 0.0
        var gpuActive = 0.0
        var thermal   = "nominal"
        
        // GPU metrics
        // idle_ratio: fraction of time GPU was idle; active = 1 - idle_ratio
        // freq_hz: already in MHz despite the name
        if let gpu = plist["gpu"] as? [String: Any] {
            let idleRatio = gpu["idle_ratio"] as? Double ?? 1.0
            gpuUtil   = (1.0 - idleRatio) * 100
            gpuActive = gpuUtil
            gpuFreq   = gpu["freq_hz"] as? Double ?? 0  // already MHz
        }
        
        // Power metrics + CPU utilization from per-core idle ratios
        if let processor = plist["processor"] as? [String: Any] {
            cpuPwr = processor["cpu_power"] as? Double ?? 0
            gpuPwr = processor["gpu_power"] as? Double ?? 0
            anePwr = processor["ane_power"] as? Double ?? 0
            pkgPwr = processor["combined_power"] as? Double ?? 0

            // mW → W
            cpuPwr /= 1000
            gpuPwr /= 1000
            anePwr /= 1000
            pkgPwr /= 1000

            // CPU utilization = average (1 - idle_ratio) across all logical cores
            if let clusters = processor["clusters"] as? [[String: Any]] {
                var totalActive = 0.0
                var totalCores  = 0
                for cluster in clusters {
                    if let cpus = cluster["cpus"] as? [[String: Any]] {
                        for cpu in cpus {
                            if let idle = cpu["idle_ratio"] as? Double {
                                totalActive += (1.0 - idle)
                                totalCores  += 1
                            }
                        }
                    }
                }
                if totalCores > 0 {
                    cpuUtil = min(100.0, (totalActive / Double(totalCores)) * 100.0)
                }
            }
        }
        
        // Thermal
        if let thermDict = plist["thermal_pressure"] as? String {
            thermal = thermDict
        }
        
        return GPUMetrics(
            gpuUtilization: gpuUtil,
            gpuFrequency: gpuFreq,
            gpuPower: gpuPwr,
            cpuUtilization: cpuUtil,
            cpuPower: cpuPwr,
            anePower: anePwr,
            packagePower: pkgPwr,
            gpuActiveResidency: gpuActive,
            thermalPressure: thermal,
            timestamp: Date()
        )
    }
    
    // MARK: - Simulation Mode (when sudo not available)
    private var simTimer: Timer?
    private var simPhase: Double = 0
    
    func startSimulation(handler: @escaping (GPUMetrics) -> Void) {
        simTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.simPhase += 0.1
            
            let base = 30.0 + sin(self.simPhase) * 20
            let spike = Double.random(in: -5...15)
            let gpuUtil = min(100, max(0, base + spike))
            let gpuPwr = gpuUtil * 0.08 + Double.random(in: 0...0.5)
            let cpuPwr = 4.0 + Double.random(in: 0...3)
            let freq = 700 + gpuUtil * 10
            
            let cpuUtil = min(100, max(0, 15.0 + sin(self.simPhase * 0.7) * 10 + Double.random(in: -5...5)))
            let metrics = GPUMetrics(
                gpuUtilization: gpuUtil,
                gpuFrequency: freq,
                gpuPower: gpuPwr,
                cpuUtilization: cpuUtil,
                cpuPower: cpuPwr,
                anePower: 0.2,
                packagePower: cpuPwr + gpuPwr + 0.2,
                gpuActiveResidency: gpuUtil,
                thermalPressure: gpuUtil > 80 ? "moderate" : "nominal",
                timestamp: Date()
            )

            self.gpuHistory.add(metrics.gpuUtilization)
            self.powerHistory.add(metrics.gpuPower)
            self.cpuHistory.add(metrics.cpuUtilization)
            handler(metrics)
        }
    }
    
    func stop() {
        process?.terminate()
        simTimer?.invalidate()
    }
}
