import Darwin
import Foundation
import IOKit

public struct CPUTicks: Sendable, Equatable {
    public var user: UInt64
    public var system: UInt64
    public var idle: UInt64
    public var nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user; self.system = system; self.idle = idle; self.nice = nice
    }

    var busy: UInt64 { user &+ system &+ nice }
    var total: UInt64 { busy &+ idle }
}

/// Uso de CPU entre dos muestras, 0…100. Sin muestra previa o sin delta → 0.
public func cpuUsage(previous: CPUTicks?, current: CPUTicks) -> Double {
    guard let p = previous, current.total > p.total, current.busy >= p.busy else { return 0 }
    let dTotal = Double(current.total - p.total)
    let dBusy = Double(current.busy - p.busy)
    return min(100, max(0, dBusy / dTotal * 100))
}

public struct CPUSample: Sendable, Equatable {
    public var total: Double
    public var perCore: [Double]
    public init(total: Double = 0, perCore: [Double] = []) {
        self.total = total; self.perCore = perCore
    }
}

public final class CPUSampler: @unchecked Sendable {
    private var previous: [CPUTicks] = []

    public init() {}

    public func sample() -> CPUSample {
        let current = Self.readTicks()
        var perCore: [Double] = []
        perCore.reserveCapacity(current.count)
        for (i, t) in current.enumerated() {
            perCore.append(cpuUsage(previous: i < previous.count ? previous[i] : nil, current: t))
        }
        previous = current
        let total = perCore.isEmpty ? 0 : perCore.reduce(0, +) / Double(perCore.count)
        return CPUSample(total: total, perCore: perCore)
    }

    static func readTicks() -> [CPUTicks] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        var result: [CPUTicks] = []
        let stride = Int(CPU_STATE_MAX)
        for c in 0..<Int(count) {
            let base = c * stride
            func v(_ s: Int32) -> UInt64 { UInt64(UInt32(bitPattern: info[base + Int(s)])) }
            result.append(CPUTicks(user: v(CPU_STATE_USER), system: v(CPU_STATE_SYSTEM),
                                   idle: v(CPU_STATE_IDLE), nice: v(CPU_STATE_NICE)))
        }
        return result
    }
}

// MARK: - sysctl helpers

func sysctlInt(_ name: String) -> Int? {
    var value: Int64 = 0
    var size = MemoryLayout<Int64>.size
    guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
    if size == MemoryLayout<Int32>.size { return Int(Int32(truncatingIfNeeded: value)) }
    return Int(value)
}

func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buf = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
    return String(cString: buf)
}

public func systemUptime() -> TimeInterval {
    var tv = timeval()
    var size = MemoryLayout<timeval>.size
    var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
    guard sysctl(&mib, 2, &tv, &size, nil, 0) == 0 else { return ProcessInfo.processInfo.systemUptime }
    let boot = Double(tv.tv_sec) + Double(tv.tv_usec) / 1_000_000
    return Date().timeIntervalSince1970 - boot
}

public struct CPUStaticInfo: Sendable, Equatable {
    public var brand: String
    public var physicalCores: Int
    public var performanceCores: Int
    public var efficiencyCores: Int
    public var logicalCores: Int
    public var sockets: Int
    public var maxFrequencyGHz: Double?
    public var virtualization: Bool
    public var l1Cache: UInt64?
    public var l2Cache: UInt64?
    public var l3Cache: UInt64?

    public static let empty = CPUStaticInfo(brand: "", physicalCores: 0, performanceCores: 0, efficiencyCores: 0,
                                            logicalCores: 0, sockets: 1, maxFrequencyGHz: nil,
                                            virtualization: false, l1Cache: nil, l2Cache: nil, l3Cache: nil)

    public static func read() -> CPUStaticInfo {
        let logical = sysctlInt("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount
        let p = sysctlInt("hw.perflevel0.logicalcpu")
        let e = sysctlInt("hw.perflevel1.logicalcpu")
        func cache(_ names: [String]) -> UInt64? {
            for n in names { if let v = sysctlInt(n), v > 0 { return UInt64(v) } }
            return nil
        }
        return CPUStaticInfo(
            brand: sysctlString("machdep.cpu.brand_string") ?? "CPU",
            physicalCores: sysctlInt("hw.physicalcpu") ?? logical,
            performanceCores: p ?? logical,
            efficiencyCores: e ?? 0,
            logicalCores: logical,
            sockets: sysctlInt("hw.packages") ?? 1,
            maxFrequencyGHz: readMaxFrequencyGHz(),
            virtualization: (sysctlInt("kern.hv_support") ?? 0) == 1,
            l1Cache: cache(["hw.perflevel0.l1dcachesize", "hw.l1dcachesize"]),
            l2Cache: cache(["hw.perflevel0.l2cachesize", "hw.l2cachesize"]),
            l3Cache: cache(["hw.l3cachesize"])
        )
    }

    /// Intel: hw.cpufrequency_max. Apple Silicon: estados de voltaje del nodo `pmgr` (cluster P).
    static func readMaxFrequencyGHz() -> Double? {
        if let hz = sysctlInt("hw.cpufrequency_max"), hz > 0 { return Double(hz) / 1e9 }
        let matching = IOServiceNameMatching("pmgr")
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            for key in ["voltage-states5-sram", "voltage-states5"] {
                guard let data = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? Data else { continue }
                // Pares (frecuencia, voltaje) de UInt32 little-endian.
                var maxFreq: UInt32 = 0
                data.withUnsafeBytes { raw in
                    let n = raw.count / 8
                    for i in 0..<n {
                        let f = raw.loadUnaligned(fromByteOffset: i * 8, as: UInt32.self)
                        maxFreq = max(maxFreq, f)
                    }
                }
                guard maxFreq > 0 else { continue }
                // En M1 los valores vienen en Hz; en chips posteriores en kHz.
                let ghz = maxFreq > 100_000_000 ? Double(maxFreq) / 1e9 : Double(maxFreq) / 1e6
                if ghz > 0.5, ghz < 10 { best = max(best ?? 0, ghz) }
            }
        }
        return best
    }
}
