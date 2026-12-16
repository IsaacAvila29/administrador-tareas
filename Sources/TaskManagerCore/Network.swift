import Darwin
import Foundation
import SystemConfiguration

public struct InterfaceCounters: Sendable, Equatable {
    public var rxBytes: UInt32
    public var txBytes: UInt32
}

/// Delta de un contador de 32 bits que puede dar la vuelta.
public func counterDelta(previous: UInt32, current: UInt32) -> UInt64 {
    UInt64(current &- previous)
}

/// Bits por segundo (enviar, recibir). Sin previa o intervalo inválido → 0.
public func networkRates(previous: InterfaceCounters?, current: InterfaceCounters, interval: TimeInterval)
    -> (sendBps: Double, receiveBps: Double) {
    guard let p = previous, interval > 0 else { return (0, 0) }
    return (Double(counterDelta(previous: p.txBytes, current: current.txBytes)) * 8 / interval,
            Double(counterDelta(previous: p.rxBytes, current: current.rxBytes)) * 8 / interval)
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

        var counters: [String: InterfaceCounters] = [:]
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
                if let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self).pointee {
                    counters[name] = InterfaceCounters(rxBytes: data.ifi_ibytes, txBytes: data.ifi_obytes)
                }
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
            case kSCNetworkInterfaceTypeIEEE80211 as String: kind = "Wi-Fi"
            case kSCNetworkInterfaceTypeEthernet as String: kind = "Ethernet"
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
