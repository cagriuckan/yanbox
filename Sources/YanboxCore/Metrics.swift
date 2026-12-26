import Darwin
import Foundation
import IOKit.ps

public struct ProcessUsage: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let cpu: Double
    public init(name: String, cpu: Double) { self.name = name; self.cpu = cpu }
}

public struct BatteryState: Equatable, Sendable {
    public let percent: Int
    public let isCharging: Bool
    public let onAC: Bool
    public init(percent: Int, isCharging: Bool, onAC: Bool) {
        self.percent = percent; self.isCharging = isCharging; self.onAC = onAC
    }
}

public struct CPUTicks: Equatable, Sendable {
    public var busy: UInt32
    public var idle: UInt32
    public init(busy: UInt32, idle: UInt32) { self.busy = busy; self.idle = idle }

    /// Share of busy time (0...1) since an earlier reading. The kernel counters may wrap.
    public func load(since old: CPUTicks) -> Double {
        let b = Double(busy &- old.busy), i = Double(idle &- old.idle)
        return b + i > 0 ? b / (b + i) : 0
    }
}

public struct NetCounters: Equatable, Sendable {
    public var received: UInt32
    public var sent: UInt32
    public init(received: UInt32, sent: UInt32) { self.received = received; self.sent = sent }
}

public enum Metrics {
    public static func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks // user, system, idle, nice
        return CPUTicks(busy: t.0 &+ t.1 &+ t.3, idle: t.2)
    }

    /// Used memory as Activity Monitor counts it: app memory + wired + compressed.
    public static func memoryUsed() -> UInt64? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let app = Int64(info.internal_page_count) - Int64(info.purgeable_count)
        let pages = max(0, app) + Int64(info.wire_count) + Int64(info.compressor_page_count)
        return UInt64(pages) * UInt64(getpagesize())
    }

    public static func disk() -> (used: Int64, total: Int64)? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage else { return nil }
        return (Int64(total) - free, Int64(total))
    }

    /// Byte counters per physical interface (en*), so VPN traffic is not counted twice.
    public static func netCounters() -> [String: NetCounters] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return [:] }
        defer { freeifaddrs(head) }
        var out: [String: NetCounters] = [:]
        var p = head
        while let cur = p {
            defer { p = cur.pointee.ifa_next }
            guard let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = cur.pointee.ifa_data else { continue }
            let name = String(cString: cur.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            out[name] = NetCounters(received: d.ifi_ibytes, sent: d.ifi_obytes)
        }
        return out
    }

    /// Bytes moved between two readings. Interfaces missing from either reading are skipped.
    public static func netDelta(from old: [String: NetCounters], to new: [String: NetCounters]) -> (down: UInt64, up: UInt64) {
        var down: UInt64 = 0, up: UInt64 = 0
        for (name, n) in new {
            guard let o = old[name] else { continue }
            down += delta(o.received, n.received)
            up += delta(o.sent, n.sent)
        }
        return (down, up)
    }

    /// 32-bit counters wrap at 4 GB; a drop from a low value is an interface reset, not a wrap.
    private static func delta(_ old: UInt32, _ new: UInt32) -> UInt64 {
        if new >= old { return UInt64(new - old) }
        return old > UInt32.max / 2 ? UInt64(new &- old) : 0
    }

    public static func battery() -> BatteryState? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int,
                  let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return BatteryState(percent: now * 100 / max,
                                isCharging: d[kIOPSIsChargingKey] as? Bool ?? false,
                                onAC: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }

    public static func topProcesses(limit: Int = 5) -> [ProcessUsage] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-Aceo", "pcpu=,comm=", "-r"]
        p.environment = ["LC_ALL": "C"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return parseProcesses(String(decoding: data, as: UTF8.self), limit: limit)
    }

    /// Processes with the same name (browser helpers, for example) are added together.
    public static func parseProcesses(_ text: String, limit: Int) -> [ProcessUsage] {
        var sum: [String: Double] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let cpu = Double(parts[0]) else { continue }
            sum[parts[1].trimmingCharacters(in: .whitespaces), default: 0] += cpu
        }
        return sum.map { ProcessUsage(name: $0.key, cpu: $0.value) }
            .sorted { ($0.cpu, $1.name) > ($1.cpu, $0.name) }
            .prefix(limit).map { $0 }
    }
}
