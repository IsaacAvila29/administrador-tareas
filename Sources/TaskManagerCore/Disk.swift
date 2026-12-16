import Foundation
import IOKit
import IOKit.storage

public struct DiskCounters: Sendable, Equatable {
    public var bytesRead: UInt64, bytesWritten: UInt64, readTimeNs: UInt64, writeTimeNs: UInt64
    public init(bytesRead: UInt64, bytesWritten: UInt64, readTimeNs: UInt64, writeTimeNs: UInt64) {
        self.bytesRead = bytesRead; self.bytesWritten = bytesWritten
        self.readTimeNs = readTimeNs; self.writeTimeNs = writeTimeNs
    }
}

public struct DiskSample: Sendable, Identifiable, Equatable {
    public var id: String          // "disk0"
    public var index: Int
    public var name: String        // "Disco 0 (Macintosh HD)"
    public var model: String?
    public var capacity: UInt64
    public var isSSD: Bool
    public var isInternal: Bool
    public var readBps: Double = 0
    public var writeBps: Double = 0
    public var activePercent: Double = 0
}

/// Sin muestra previa, intervalo inválido o contadores que retroceden → ceros.
public func diskRates(previous: DiskCounters?, current: DiskCounters, interval: TimeInterval)
    -> (readBps: Double, writeBps: Double, activePercent: Double) {
    guard let p = previous, interval > 0 else { return (0, 0, 0) }
    func d(_ a: UInt64, _ b: UInt64) -> Double { b >= a ? Double(b - a) : 0 }
    let busyNs = d(p.readTimeNs, current.readTimeNs) + d(p.writeTimeNs, current.writeTimeNs)
    return (d(p.bytesRead, current.bytesRead) / interval,
            d(p.bytesWritten, current.bytesWritten) / interval,
            min(100, busyNs / (interval * 1e9) * 100))
}

public final class DiskSampler: @unchecked Sendable {
    private var previous: [String: DiskCounters] = [:]

    public init() {}

    public func sample(interval: TimeInterval) -> [DiskSample] {
        var result: [DiskSample] = []
        var seen: [String: DiskCounters] = [:]
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"),
                                           &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        let bootName = Self.bootVolumeName()

        while case let driver = IOIteratorNext(iterator), driver != 0 {
            defer { IOObjectRelease(driver) }
            guard let stats = property(driver, "Statistics") as? [String: Any],
                  let media = firstChild(driver, conformingTo: "IOMedia") else { continue }
            defer { IOObjectRelease(media) }
            guard let bsd = property(media, "BSD Name") as? String, bsd.hasPrefix("disk"),
                  let index = Int(bsd.dropFirst(4)) else { continue }
            let size = (property(media, "Size") as? NSNumber)?.uint64Value ?? 0
            var model: String?
            var isSSD = false
            var internal = false
            var parent: io_registry_entry_t = 0
            if IORegistryEntryGetParentEntry(driver, kIOServicePlane, &parent) == KERN_SUCCESS {
                defer { IOObjectRelease(parent) }
                if let ch = property(parent, "Device Characteristics") as? [String: Any] {
                    model = (ch["Product Name"] as? String)?.trimmingCharacters(in: .whitespaces)
                    isSSD = (ch["Medium Type"] as? String) == "Solid State"
                }
                if let proto = property(parent, "Protocol Characteristics") as? [String: Any] {
                    internal = (proto["Physical Interconnect Location"] as? String) == "Internal"
                }
            }
            func num(_ k: String) -> UInt64 { (stats[k] as? NSNumber)?.uint64Value ?? 0 }
            let counters = DiskCounters(bytesRead: num("Bytes (Read)"), bytesWritten: num("Bytes (Write)"),
                                        readTimeNs: num("Total Time (Read)"), writeTimeNs: num("Total Time (Write)"))
            seen[bsd] = counters
            let r = diskRates(previous: previous[bsd], current: counters, interval: interval)
            let label = internal && index == 0 && bootName != nil ? "Disco \(index) (\(bootName!))" : "Disco \(index)"
            result.append(DiskSample(id: bsd, index: index, name: label, model: model, capacity: size,
                                     isSSD: isSSD, isInternal: internal,
                                     readBps: r.readBps, writeBps: r.writeBps, activePercent: r.activePercent))
        }
        previous = seen
        return result.sorted { $0.index < $1.index }
    }

    static func bootVolumeName() -> String? {
        try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey]).volumeName
    }
}

// MARK: - IOKit helpers

func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

func firstChild(_ entry: io_registry_entry_t, conformingTo cls: String) -> io_registry_entry_t? {
    var it: io_iterator_t = 0
    guard IORegistryEntryGetChildIterator(entry, kIOServicePlane, &it) == KERN_SUCCESS else { return nil }
    defer { IOObjectRelease(it) }
    while case let child = IOIteratorNext(it), child != 0 {
        if IOObjectConformsTo(child, cls) != 0 { return child }
        IOObjectRelease(child)
    }
    return nil
}
