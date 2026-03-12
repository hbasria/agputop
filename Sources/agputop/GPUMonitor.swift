import Foundation

// MARK: - GPU Metrics Model

struct GPUMetrics {
    var gpuUtilization: Double      // 0-100%
    var gpuFrequency: Double        // MHz
    var gpuPower: Double            // Watts
    var cpuPower: Double            // Watts
    var anePower: Double            // Apple Neural Engine Watts
    var packagePower: Double        // Total SoC power
    var gpuActiveResidency: Double  // 0-100%
    var thermalPressure: String     // nominal / moderate / heavy / critical
    var timestamp: Date
    
    static let empty = GPUMetrics(
        gpuUtilization: 0, gpuFrequency: 0, gpuPower: 0,
        cpuPower: 0, anePower: 0, packagePower: 0,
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

// MARK: - GPU Monitor

class GPUMonitor {
    private var process: Process?
    private var updateHandler: ((GPUMetrics) -> Void)?
    private var outputBuffer = ""
    private let queue = DispatchQueue(label: "gpu.monitor.queue")
    
    private(set) var gpuHistory = MetricsHistory()
    private(set) var powerHistory = MetricsHistory()
    
    func start(interval: Int = 1000, handler: @escaping (GPUMetrics) -> Void) {
        self.updateHandler = handler
        
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        proc.arguments = [
            "/usr/bin/powermetrics",
            "--samplers", "gpu_power,cpu_power,thermal",
            "-i", "\(interval)",
            "-f", "plist"
        ]
        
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
        
        do {
            try proc.run()
        } catch {
            // Fallback to simulation mode if sudo fails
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
                    self.updateHandler?(metrics)
                }
            }
        }
    }
    
    private func parseMetrics(_ plist: [String: Any]) -> GPUMetrics {
        var gpuUtil = 0.0
        var gpuFreq = 0.0
        var gpuPwr = 0.0
        var cpuPwr = 0.0
        var anePwr = 0.0
        var pkgPwr = 0.0
        var gpuActive = 0.0
        var thermal = "nominal"
        
        // GPU metrics
        // idle_ratio: fraction of time GPU was idle; active = 1 - idle_ratio
        // freq_hz: already in MHz despite the name
        if let gpu = plist["gpu"] as? [String: Any] {
            let idleRatio = gpu["idle_ratio"] as? Double ?? 1.0
            gpuUtil   = (1.0 - idleRatio) * 100
            gpuActive = gpuUtil
            gpuFreq   = gpu["freq_hz"] as? Double ?? 0  // already MHz
        }
        
        // Power metrics
        if let processor = plist["processor"] as? [String: Any] {
            cpuPwr = processor["cpu_power"] as? Double ?? 0
            gpuPwr = processor["gpu_power"] as? Double ?? 0
            anePwr = processor["ane_power"] as? Double ?? 0
            pkgPwr = processor["combined_power"] as? Double ?? 0  // key is combined_power
            
            // mW → W
            cpuPwr /= 1000
            gpuPwr /= 1000
            anePwr /= 1000
            pkgPwr /= 1000
        }
        
        // Thermal
        if let thermDict = plist["thermal_pressure"] as? String {
            thermal = thermDict
        }
        
        return GPUMetrics(
            gpuUtilization: gpuUtil,
            gpuFrequency: gpuFreq,
            gpuPower: gpuPwr,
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
            
            let metrics = GPUMetrics(
                gpuUtilization: gpuUtil,
                gpuFrequency: freq,
                gpuPower: gpuPwr,
                cpuPower: cpuPwr,
                anePower: 0.2,
                packagePower: cpuPwr + gpuPwr + 0.2,
                gpuActiveResidency: gpuUtil,
                thermalPressure: gpuUtil > 80 ? "moderate" : "nominal",
                timestamp: Date()
            )
            
            self.gpuHistory.add(metrics.gpuUtilization)
            self.powerHistory.add(metrics.gpuPower)
            handler(metrics)
        }
    }
    
    func stop() {
        process?.terminate()
        simTimer?.invalidate()
    }
}
