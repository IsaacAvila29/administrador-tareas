import Darwin
import Foundation

public struct VMPages: Sendable, Equatable {
    public var free: UInt64, active: UInt64, inactive: UInt64, speculative: UInt64
    public var wired: UInt64, compressed: UInt64, purgeable: UInt64, external: UInt64

    public init(free: UInt64 = 0, active: UInt64 = 0, inactive: UInt64 = 0, speculative: UInt64 = 0,
                wired: UInt64 = 0, compressed: UInt64 = 0, purgeable: UInt64 = 0, external: UInt64 = 0) {
        self.free = free; self.active = active; self.inactive = inactive; self.speculative = speculative
        self.wired = wired; self.compressed = compressed; self.purgeable = purgeable; self.external = external
    }
}

public struct MemoryStats: Sendable, Equatable {
    public var total: UInt64 = 0
    public var used: UInt64 = 0
    public var available: UInt64 = 0
    public var compressed: UInt64 = 0
    public var wired: UInt64 = 0
    public var appMemory: UInt64 = 0
    public var cached: UInt64 = 0
    public var free: UInt64 = 0
    public var swapUsed: UInt64 = 0
    public var swapTotal: UInt64 = 0
    public var pressurePercent: Double?

    public init() {}

    public var usedPercent: Double { total == 0 ? 0 : Double(used) / Double(total) * 100 }
}

/// Mismas definiciones que el Monitor de Actividad.
public func makeMemoryStats(pages: VMPages, pageSize: UInt64, total: UInt64, swapUsed: UInt64,
                            swapTotal: UInt64, pressureLevel: Int?) -> MemoryStats {
    let anon = pages.active &+ pages.inactive &+ pages.speculative
    let fileBacked = pages.purgeable &+ pages.external
    let appPages = anon > fileBacked ? anon - fileBacked : 0
    var s = MemoryStats()
    s.total = total
    s.appMemory = appPages * pageSize
    s.wired = pages.wired * pageSize
    s.compressed = pages.compressed * pageSize
    s.used = min(total, s.appMemory + s.wired + s.compressed)
    s.cached = fileBacked * pageSize
    s.available = total - s.used
    s.free = pages.free * pageSize
    s.swapUsed = swapUsed
    s.swapTotal = swapTotal
    if let level = pressureLevel { s.pressurePercent = Double(max(0, min(100, 100 - level))) }
    return s
}

public final class MemorySampler: @unchecked Sendable {
    private let total: UInt64
    private let pageSize: UInt64

    public init() {
        total = UInt64(sysctlInt("hw.memsize") ?? Int(ProcessInfo.processInfo.physicalMemory))
        var size: vm_size_t = 0
        host_page_size(mach_host_self(), &size)
        pageSize = UInt64(size == 0 ? 16384 : size)
    }

    public func sample() -> MemoryStats {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        var pages = VMPages()
        if kr == KERN_SUCCESS {
            pages = VMPages(free: UInt64(stats.free_count), active: UInt64(stats.active_count),
                            inactive: UInt64(stats.inactive_count), speculative: UInt64(stats.speculative_count),
                            wired: UInt64(stats.wire_count), compressed: UInt64(stats.compressor_page_count),
                            purgeable: UInt64(stats.purgeable_count), external: UInt64(stats.external_page_count))
        }
        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let hasSwap = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0
        return makeMemoryStats(pages: pages, pageSize: pageSize, total: total,
                               swapUsed: hasSwap ? swap.xsu_used : 0, swapTotal: hasSwap ? swap.xsu_total : 0,
                               pressureLevel: sysctlInt("kern.memorystatus_level"))
    }
}
