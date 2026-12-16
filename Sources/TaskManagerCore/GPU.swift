import Foundation
import IOKit

public final class GPUSampler: @unchecked Sendable {
    public let name: String

    public init() {
        name = Self.readName() ?? ((sysctlString("machdep.cpu.brand_string") ?? "GPU"))
    }

    /// Uso de GPU 0…100, o nil si no se puede leer.
    public func sample() -> Double? { stats()?.utilization }

    /// Estadísticas completas de la GPU, o nil si no se pueden leer.
    public func stats() -> GPUStats? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var best: GPUStats?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let raw = property(entry, "PerformanceStatistics") as? [String: Any],
                  let s = makeGPUStats(raw) else { continue }
            if best == nil || s.utilization > best!.utilization { best = s }
        }
        return best
    }

    static func readName() -> String? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            if let s = property(entry, "model") as? String { return s }
            if let d = property(entry, "model") as? Data {
                return String(decoding: d.prefix { $0 != 0 }, as: UTF8.self)
            }
        }
        return nil
    }
}

public struct GPUStats: Sendable, Equatable {
    public var utilization: Double
    public var renderer: Double?
    public var tiler: Double?
    public var memoryInUse: UInt64?
    public var memoryAllocated: UInt64?

    public init(utilization: Double, renderer: Double? = nil, tiler: Double? = nil,
                memoryInUse: UInt64? = nil, memoryAllocated: UInt64? = nil) {
        self.utilization = utilization; self.renderer = renderer; self.tiler = tiler
        self.memoryInUse = memoryInUse; self.memoryAllocated = memoryAllocated
    }
}

/// Interpreta el diccionario PerformanceStatistics de IOAccelerator. Sin "Device Utilization %" → nil.
public func makeGPUStats(_ raw: [String: Any]) -> GPUStats? {
    func pct(_ k: String) -> Double? { (raw[k] as? NSNumber).map { min(100, max(0, $0.doubleValue)) } }
    func bytes(_ k: String) -> UInt64? { (raw[k] as? NSNumber)?.uint64Value }
    guard let util = pct("Device Utilization %") else { return nil }
    return GPUStats(utilization: util, renderer: pct("Renderer Utilization %"), tiler: pct("Tiler Utilization %"),
                    memoryInUse: bytes("In use system memory"), memoryAllocated: bytes("Alloc system memory"))
}
