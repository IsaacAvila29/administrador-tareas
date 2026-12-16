import Darwin
import Foundation
import SystemConfiguration

public struct InterfaceCounters: Sendable, Equatable {
    public var rxBytes: UInt64
    public var txBytes: UInt64
}

/// Delta de un contador de 32 bits que puede dar la vuelta.
public func counterDelta(previous: UInt32, current: UInt32) -> UInt64 {
    UInt64(current &- previous)
}

/// Bits por segundo (enviar, recibir). Sin previa o intervalo inválido → 0.
public func networkRates(previous: InterfaceCounters?, current: InterfaceCounters, interval: TimeInterval)
    -> (sendBps: Double, receiveBps: Double) {
    guard let p = previous, interval > 0 else { return (0, 0) }
    // Contadores de 64 bits: si retroceden es un reinicio, no una vuelta → 0.
    func d(_ a: UInt64, _ b: UInt64) -> Double { b >= a ? Double(b - a) : 0 }
    return (d(p.txBytes, current.txBytes) * 8 / interval, d(p.rxBytes, current.rxBytes) * 8 / interval)
}

/// Contadores de bytes de 64 bits por interfaz (sysctl NET_RT_IFLIST2 → if_data64).
public func readInterfaceCounters64() -> [String: InterfaceCounters] {
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
    var len = 0
    guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return [:] }
    var buf = [UInt8](repeating: 0, count: len)
    guard sysctl(&mib, 6, &buf, &len, nil, 0) == 0 else { return [:] }
    var result: [String: InterfaceCounters] = [:]
    buf.withUnsafeBytes { raw in
        var offset = 0
        while offset + MemoryLayout<if_msghdr>.size <= len {
            let hdr = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
            let msgLen = Int(hdr.ifm_msglen)
            guard msgLen > 0 else { break }
            if Int32(hdr.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= len {
                let m = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                if if_indextoname(UInt32(m.ifm_index), &name) != nil {
                    result[String(cString: name)] = InterfaceCounters(rxBytes: m.ifm_data.ifi_ibytes,
                                                                      txBytes: m.ifm_data.ifi_obytes)
                }
            }
            offset += msgLen
        }
    }
    return result
}

public struct NetworkSample: Sendable, Identifiable, Equatable {
    public var id: String           // "en0"
    public var displayName: String  // "Wi-Fi", "Ethernet"
    public var adapterName: String  // nombre largo del adaptador
    public var kind: String
    public var sendBps: Double = 0
    public var receiveBps: Double = 0
    public var ipv4: String?
    public var ipv6: String?
}

public final class NetworkSampler: @unchecked Sendable {
    private var previous: [String: InterfaceCounters] = [:]
    private var names: [String: (display: String, adapter: String, kind: String)] = [:]
    private var namesLoadedAt = Date.distantPast

    static let excludedPrefixes = ["lo", "bridge", "utun", "awdl", "llw", "anpi", "ap", "gif", "stf", "vmenet"]

    public init() {}

    public func sample(interval: TimeInterval) -> [NetworkSample] {
        if Date().timeIntervalSince(namesLoadedAt) > 30 { loadNames() }
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return [] }
        defer { freeifaddrs(ifap) }

        let counters = readInterfaceCounters64()
        var flagsOK: Set<String> = []
        var v4: [String: String] = [:]
        var v6: [String: String] = [:]

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let name = String(cString: ifa.ifa_name)
            guard !Self.excludedPrefixes.contains(where: { name.hasPrefix($0) }),
                  let addr = ifa.ifa_addr else { continue }
            let flags = Int32(ifa.ifa_flags)
            let up = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0 && (flags & IFF_LOOPBACK) == 0
            switch Int32(addr.pointee.sa_family) {
            case AF_LINK:
                if up { flagsOK.insert(name) }
            case AF_INET:
                if v4[name] == nil, let s = Self.address(addr) { v4[name] = s }
            case AF_INET6:
                if v6[name] == nil, let s = Self.address(addr), !s.lowercased().hasPrefix("fe80") { v6[name] = s }
            default: break
            }
        }

        var result: [NetworkSample] = []
        for (name, c) in counters where flagsOK.contains(name) && (v4[name] != nil || v6[name] != nil) {
            let r = networkRates(previous: previous[name], current: c, interval: interval)
            let n = names[name] ?? (display: name, adapter: name, kind: "Desconocido")
            result.append(NetworkSample(id: name, displayName: n.display, adapterName: n.adapter, kind: n.kind,
                                        sendBps: r.sendBps, receiveBps: r.receiveBps,
                                        ipv4: v4[name], ipv6: v6[name]))
        }
        previous = counters
        return result.sorted { a, b in
            a.kind == b.kind ? a.id.localizedStandardCompare(b.id) == .orderedAscending : a.kind < b.kind
        }
    }

    private func loadNames() {
        namesLoadedAt = Date()
        guard let all = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return }
        for iface in all {
            guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String? else { continue }
            let type = SCNetworkInterfaceGetInterfaceType(iface) as String? ?? ""
            let local = SCNetworkInterfaceGetLocalizedDisplayName(iface) as String? ?? bsd
            let kind: String
            switch type {
            case String(kSCNetworkInterfaceTypeIEEE80211): kind = "Wi-Fi"
            case String(kSCNetworkInterfaceTypeEthernet): kind = "Ethernet"
            default: kind = local
            }
            names[bsd] = (display: kind == "Wi-Fi" || kind == "Ethernet" ? kind : local, adapter: local, kind: kind)
        }
    }

    static func address(_ sa: UnsafeMutablePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
        else { return nil }
        return String(cString: host).components(separatedBy: "%").first
    }
}
