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
    public var volumeName: String? = nil
    public var storageTotal: UInt64? = nil
    public var storageUsed: UInt64? = nil

    public var storageUsedPercent: Double? { storagePercent(used: storageUsed, total: storageTotal) }
}

/// Porcentaje de almacenamiento ocupado; nil si no hay datos o el total es 0.
public func storagePercent(used: UInt64?, total: UInt64?) -> Double? {
    guard let used, let total, total > 0 else { return nil }
    return min(100, Double(used) / Double(total) * 100)
}

/// Espacio de un contenedor (o partición) montado en un disco físico.
public struct VolumeSpace: Sendable, Equatable {
    public var physicalDisk: String   // "disk0"
    public var container: String      // disco entero lógico, p. ej. "disk3" (APFS) o el propio "disk4"
    public var name: String
    public var total: UInt64
    public var available: UInt64
    public init(physicalDisk: String, container: String, name: String, total: UInt64, available: UInt64) {
        self.physicalDisk = physicalDisk; self.container = container; self.name = name
        self.total = total; self.available = available
    }
}

/// Clave de contenedor: el disco entero lógico si es distinto del físico (APFS); si no, la propia partición,
/// para que dos particiones HFS+/exFAT del mismo disco cuenten las dos.
public func containerKey(volumeBSD: String, firstWhole: String, physical: String) -> String {
    firstWhole != physical ? firstWhole : volumeBSD
}

/// Agrupa por disco físico sin contar dos veces los volúmenes APFS que comparten contenedor.
public func storageByDisk(_ volumes: [VolumeSpace]) -> [String: (name: String, total: UInt64, used: UInt64)] {
    var containers: [String: [String: VolumeSpace]] = [:]
    var names: [String: String] = [:]
    for v in volumes {
        if names[v.physicalDisk] == nil { names[v.physicalDisk] = v.name }
        if containers[v.physicalDisk, default: [:]][v.container] == nil {
            containers[v.physicalDisk, default: [:]][v.container] = v
        }
    }
    var result: [String: (name: String, total: UInt64, used: UInt64)] = [:]
    for (disk, byContainer) in containers {
        let total = byContainer.values.reduce(UInt64(0)) { $0 + $1.total }
        let avail = byContainer.values.reduce(UInt64(0)) { $0 + min($1.available, $1.total) }
        result[disk] = (names[disk] ?? disk, total, total - avail)
    }
    return result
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
    private var storage: [String: (name: String, total: UInt64, used: UInt64)] = [:]
    private var storageReadAt = Date.distantPast

    public init() {}

    public func sample(interval: TimeInterval) -> [DiskSample] {
        var result: [DiskSample] = []
        var seen: [String: DiskCounters] = [:]
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"),
                                           &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        if Date().timeIntervalSince(storageReadAt) > 10 {
            storage = storageByDisk(Self.mountedVolumes())
            storageReadAt = Date()
        }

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
            var isInt = false
            var parent: io_registry_entry_t = 0
            if IORegistryEntryGetParentEntry(driver, kIOServicePlane, &parent) == KERN_SUCCESS {
                defer { IOObjectRelease(parent) }
                if let ch = property(parent, "Device Characteristics") as? [String: Any] {
                    model = (ch["Product Name"] as? String)?.trimmingCharacters(in: .whitespaces)
                    isSSD = (ch["Medium Type"] as? String) == "Solid State"
                }
                if let proto = property(parent, "Protocol Characteristics") as? [String: Any] {
                    isInt = (proto["Physical Interconnect Location"] as? String) == "Internal"
                }
            }
            func num(_ k: String) -> UInt64 { (stats[k] as? NSNumber)?.uint64Value ?? 0 }
            let counters = DiskCounters(bytesRead: num("Bytes (Read)"), bytesWritten: num("Bytes (Write)"),
                                        readTimeNs: num("Total Time (Read)"), writeTimeNs: num("Total Time (Write)"))
            seen[bsd] = counters
            let r = diskRates(previous: previous[bsd], current: counters, interval: interval)
            let st = storage[bsd]
            let label = st.map { "Disco \(index) (\($0.name))" } ?? "Disco \(index)"
            result.append(DiskSample(id: bsd, index: index, name: label, model: model, capacity: size,
                                     isSSD: isSSD, isInternal: isInt,
                                     readBps: r.readBps, writeBps: r.writeBps, activePercent: r.activePercent,
                                     volumeName: st?.name, storageTotal: st?.total, storageUsed: st?.used))
        }
        previous = seen
        return result.sorted { $0.index < $1.index }
    }

    /// Volúmenes visibles montados, con su disco físico y contenedor (vía IORegistry).
    static func mountedVolumes() -> [VolumeSpace] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
                                      .volumeIsLocalKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        var result: [VolumeSpace] = []
        for url in urls {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.volumeIsLocal != false,
                  let total = v.volumeTotalCapacity, total > 0 else { continue }
            var fs = statfs()
            guard statfs(url.path, &fs) == 0 else { continue }
            let from = withUnsafeBytes(of: fs.f_mntfromname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            guard from.hasPrefix("/dev/"), let chain = physicalDisk(forBSD: String(from.dropFirst(5))) else { continue }
            let avail = v.volumeAvailableCapacityForImportantUsage.map { UInt64(max(0, $0)) }
                ?? UInt64(max(0, v.volumeAvailableCapacity ?? 0))
            result.append(VolumeSpace(physicalDisk: chain.physical, container: chain.container,
                                      name: v.volumeName ?? url.lastPathComponent,
                                      total: UInt64(total), available: avail))
        }
        // El volumen de arranque primero, para que dé nombre al disco interno.
        let boot = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey]).volumeName
        return result.filter { $0.name == boot } + result.filter { $0.name != boot }
    }

    /// Sube por el árbol de IOKit desde un volumen hasta el disco físico (el IOMedia hijo de un IOBlockStorageDriver).
    static func physicalDisk(forBSD bsd: String) -> (physical: String, container: String)? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
        guard service != 0 else { return nil }
        var entry = service
        var container: String?
        var lastMedia: String?
        for _ in 0..<40 {
            if IOObjectConformsTo(entry, "IOMedia") != 0, let name = property(entry, "BSD Name") as? String,
               (property(entry, "Whole") as? Bool) == true {
                if container == nil { container = name }
                lastMedia = name
            }
            if IOObjectConformsTo(entry, "IOBlockStorageDriver") != 0 {
                IOObjectRelease(entry)
                guard let lastMedia else { return nil }
                return (lastMedia, containerKey(volumeBSD: bsd, firstWhole: container ?? lastMedia, physical: lastMedia))
            }
            var parent: io_registry_entry_t = 0
            let kr = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            guard kr == KERN_SUCCESS else { return nil }
            entry = parent
        }
        IOObjectRelease(entry)
        return nil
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
