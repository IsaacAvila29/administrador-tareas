import Foundation
import IOKit

public final class GPUSampler: @unchecked Sendable {
    public let name: String

    public init() {
        name = Self.readName() ?? ((sysctlString("machdep.cpu.brand_string") ?? "GPU"))
    }

    /// Uso de GPU 0…100, o nil si no se puede leer.
    public func sample() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let stats = property(entry, "PerformanceStatistics") as? [String: Any],
                  let util = (stats["Device Utilization %"] as? NSNumber)?.doubleValue else { continue }
            best = max(best ?? 0, min(100, max(0, util)))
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
