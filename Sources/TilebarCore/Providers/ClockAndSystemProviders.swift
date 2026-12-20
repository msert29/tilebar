import Foundation
import Darwin
import IOKit.ps

// MARK: - ClockTicker (1 s, aligned to wall-clock second boundaries)

@MainActor
public final class ClockTicker: ObservableObject {
    @Published public private(set) var now: Date = Date()
    private let throttle = ProviderThrottleController(minInterval: 0.9)
    private var timer: Timer?

    public init() {}

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            scheduleAlignedTick()
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            stopTimer()
        }
    }

    public func setPaused(_ paused: Bool) {
        _ = throttle.setGloballyPaused(paused)
        if throttle.isActive {
            now = Date()
            scheduleAlignedTick()
        } else {
            stopTimer()
        }
    }

    private func scheduleAlignedTick() {
        stopTimer()
        guard throttle.isActive else { return }
        let current = Date()
        now = current
        // Align next fire cleanly to the start of the next wall-clock second
        let fractional = current.timeIntervalSince1970.truncatingRemainder(dividingBy: 1.0)
        let delay = max(0.05, 1.0 - fractional + 0.005)
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleAlignedTick()
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - SystemStatsProvider (CPU, RAM, Network, Disk, Battery)

public struct SystemStatsSnapshot: Equatable, Sendable {
    public var cpuPercent: Double
    public var cpuHistory: [Double]
    public var ramUsedGB: Double
    public var ramTotalGB: Double
    public var ramPercent: Double
    public var ramHistory: [Double]
    public var netDownBytesPerSec: Double
    public var netUpBytesPerSec: Double
    public var netHistory: [Double]
    public var diskUsedGB: Double
    public var diskTotalGB: Double
    public var diskFreeGB: Double
    public var diskPercent: Double
    public var batteryPercent: Int
    public var isCharging: Bool
    public var hasBattery: Bool

    public static let empty = SystemStatsSnapshot(
        cpuPercent: 0, cpuHistory: [],
        ramUsedGB: 0, ramTotalGB: 16, ramPercent: 0, ramHistory: [],
        netDownBytesPerSec: 0, netUpBytesPerSec: 0, netHistory: [],
        diskUsedGB: 0, diskTotalGB: 512, diskFreeGB: 256, diskPercent: 0,
        batteryPercent: 100, isCharging: false, hasBattery: false
    )
}

@MainActor
public final class SystemStatsProvider: ObservableObject {
    @Published public private(set) var snapshot: SystemStatsSnapshot = .empty
    @Published public private(set) var lastUpdated: Date = Date()

    private let throttle = ProviderThrottleController(minInterval: 2.0)
    private let workQueue = DispatchQueue(label: "com.tilebar.sysstats", qos: .utility)
    private var timer: Timer?

    private final class SamplerState: @unchecked Sendable {
        var prevCPUTicks: (user: UInt64, sys: UInt64, idle: UInt64, nice: UInt64)?
        var prevNetBytes: (rx: UInt64, tx: UInt64, time: TimeInterval)?
    }
    private nonisolated let samplerState = SamplerState()
    private var cpuHistory: [Double] = []
    private var ramHistory: [Double] = []
    private var netHistory: [Double] = []

    public init() {}

    public func subscribe(_ id: String, interval: TimeInterval = 2.0) {
        if throttle.subscribe(id) {
            startPolling(interval: interval)
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            stopPolling()
        }
    }

    public func setPaused(_ paused: Bool, interval: TimeInterval = 2.0) {
        _ = throttle.setGloballyPaused(paused)
        if throttle.isActive {
            startPolling(interval: interval)
        } else {
            stopPolling()
        }
    }

    public func refreshNow() {
        workQueue.async { [weak self] in
            guard let self else { return }
            let cpu = self.sampleCPU()
            let ram = self.sampleRAM()
            let net = self.sampleNetwork()
            let disk = self.sampleDisk()
            let bat = self.sampleBattery()

            Task { @MainActor in
                self.cpuHistory.append(cpu)
                if self.cpuHistory.count > 24 { self.cpuHistory.removeFirst() }

                self.ramHistory.append(ram.percent)
                if self.ramHistory.count > 24 { self.ramHistory.removeFirst() }

                let combinedKB = (net.down + net.up) / 1024.0
                self.netHistory.append(combinedKB)
                if self.netHistory.count > 24 { self.netHistory.removeFirst() }

                self.snapshot = SystemStatsSnapshot(
                    cpuPercent: cpu,
                    cpuHistory: self.cpuHistory,
                    ramUsedGB: ram.usedGB,
                    ramTotalGB: ram.totalGB,
                    ramPercent: ram.percent,
                    ramHistory: self.ramHistory,
                    netDownBytesPerSec: net.down,
                    netUpBytesPerSec: net.up,
                    netHistory: self.netHistory,
                    diskUsedGB: disk.usedGB,
                    diskTotalGB: disk.totalGB,
                    diskFreeGB: disk.freeGB,
                    diskPercent: disk.percent,
                    batteryPercent: bat.percent,
                    isCharging: bat.charging,
                    hasBattery: bat.hasBattery
                )
                self.lastUpdated = Date()
            }
        }
    }

    private func startPolling(interval: TimeInterval) {
        stopPolling()
        guard throttle.isActive else { return }
        refreshNow()
        let safeInterval = max(1.0, interval)
        timer = Timer.scheduledTimer(withTimeInterval: safeInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Low-Overhead Mach / BSD / IOKit Samplers (off main thread)

    private nonisolated func sampleCPU() -> Double {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var loadInfo = host_cpu_load_info()
        let result = withUnsafeMutablePointer(to: &loadInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let user = UInt64(loadInfo.cpu_ticks.0)
        let sys = UInt64(loadInfo.cpu_ticks.1)
        let idle = UInt64(loadInfo.cpu_ticks.2)
        let nice = UInt64(loadInfo.cpu_ticks.3)

        defer { samplerState.prevCPUTicks = (user, sys, idle, nice) }
        guard let prev = samplerState.prevCPUTicks else { return 8 }

        let dUser = user >= prev.user ? user - prev.user : 0
        let dSys = sys >= prev.sys ? sys - prev.sys : 0
        let dIdle = idle >= prev.idle ? idle - prev.idle : 0
        let dNice = nice >= prev.nice ? nice - prev.nice : 0
        let total = dUser + dSys + dIdle + dNice
        guard total > 0 else { return 0 }
        return min(100, max(0, Double(dUser + dSys + dNice) / Double(total) * 100.0))
    }

    private nonisolated func sampleRAM() -> (usedGB: Double, totalGB: Double, percent: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, totalGB, 0) }
        let pageSize = Double(vm_kernel_page_size)
        let usedPages = Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        let usedBytes = usedPages * pageSize
        let usedGB = usedBytes / 1_073_741_824.0
        let pct = totalBytes > 0 ? min(100, (usedBytes / totalBytes) * 100.0) : 0
        return (usedGB, totalGB, pct)
    }

    private nonisolated func sampleNetwork() -> (down: Double, up: Double) {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else { return (0, 0) }
        defer { freeifaddrs(ifaddrPtr) }

        var totalRX: UInt64 = 0
        var totalTX: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let data = current.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                totalRX &+= UInt64(data.pointee.ifi_ibytes)
                totalTX &+= UInt64(data.pointee.ifi_obytes)
            }
            ptr = current.pointee.ifa_next
        }

        let now = CFAbsoluteTimeGetCurrent()
        defer { samplerState.prevNetBytes = (totalRX, totalTX, now) }
        guard let prev = samplerState.prevNetBytes else { return (0, 0) }
        let dt = max(0.1, now - prev.time)
        let dRX = totalRX >= prev.rx ? Double(totalRX - prev.rx) : 0
        let dTX = totalTX >= prev.tx ? Double(totalTX - prev.tx) : 0
        return (dRX / dt, dTX / dt)
    }

    private nonisolated func sampleDisk() -> (usedGB: Double, totalGB: Double, freeGB: Double, percent: Double) {
        let rootURL = URL(fileURLWithPath: "/")
        guard let values = try? rootURL.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]) else {
            return (0, 0, 0, 0)
        }
        let total = Double(values.volumeTotalCapacity ?? 0)
        let free = Double(values.volumeAvailableCapacityForImportantUsage ?? Int64(values.volumeAvailableCapacity ?? 0))
        let used = max(0, total - free)
        let gb = 1_000_000_000.0
        let pct = total > 0 ? (used / total) * 100.0 : 0
        return (used / gb, total / gb, free / gb, pct)
    }

    private nonisolated func sampleBattery() -> (percent: Int, charging: Bool, hasBattery: Bool) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !sources.isEmpty else {
            return (100, false, false)
        }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let maxCap = desc[kIOPSMaxCapacityKey] as? Int,
                  maxCap > 0 else { continue }
            let pct = Int(round(Double(current) / Double(maxCap) * 100.0))
            let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            return (min(100, max(0, pct)), charging, true)
        }
        return (100, false, false)
    }
}
