import Foundation

private func trimmed(_ value: Double, decimals: Bool) -> String {
    decimals ? String(format: "%.1f", value) : String(format: "%.0f", value)
}

/// Bytes en base 1024: "0 B", "210 MB", "1.2 GB".
public func formatBytes(_ bytes: UInt64) -> String {
    let units = ["B", "KB", "MB", "GB", "TB", "PB"]
    var value = Double(bytes)
    var i = 0
    while value >= 1024, i < units.count - 1 {
        value /= 1024
        i += 1
    }
    if i == 0 { return "\(bytes) B" }
    return "\(trimmed(value, decimals: value < 100)) \(units[i])"
}

/// Bits por segundo, estilo Windows (base 1000): "0 Kbps", "56.0 Kbps", "216 Kbps", "1.5 Mbps".
public func formatBitRate(_ bitsPerSecond: Double) -> String {
    let bps = max(0, bitsPerSecond.isFinite ? bitsPerSecond : 0)
    let kbps = bps / 1000
    if kbps < 1000 {
        if kbps == 0 { return "0 Kbps" }
        return "\(trimmed(kbps, decimals: kbps < 100)) Kbps"
    }
    let mbps = kbps / 1000
    if mbps < 1000 { return "\(trimmed(mbps, decimals: mbps < 100)) Mbps" }
    let gbps = mbps / 1000
    return "\(trimmed(gbps, decimals: gbps < 100)) Gbps"
}

/// Bytes por segundo: "0 KB/s", "350 KB/s", "12.4 MB/s".
public func formatByteRate(_ bytesPerSecond: Double) -> String {
    let b = max(0, bytesPerSecond.isFinite ? bytesPerSecond : 0)
    let kb = b / 1024
    if kb < 1024 {
        if kb == 0 { return "0 KB/s" }
        return "\(trimmed(kb, decimals: kb < 10)) KB/s"
    }
    let mb = kb / 1024
    if mb < 1024 { return "\(trimmed(mb, decimals: mb < 100)) MB/s" }
    return "\(trimmed(mb / 1024, decimals: true)) GB/s"
}

/// Tiempo activo "d:hh:mm:ss".
public func formatUptime(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds))
    let d = total / 86400
    let h = (total % 86400) / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    return String(format: "%d:%02d:%02d:%02d", d, h, m, s)
}

/// Porcentaje entero: "36%".
public func formatPercent(_ value: Double) -> String {
    let v = value.isFinite ? value : 0
    return "\(Int(v.rounded()))%"
}

/// Siguiente valor "bonito" (1, 2, 5 × 10ⁿ) ≥ x, para la escala automática de las gráficas.
public func niceCeiling(_ x: Double) -> Double {
    guard x.isFinite, x > 0 else { return 1 }
    let e = floor(log10(x))
    let base = pow(10, e)
    let f = x / base
    let nice: Double = f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10
    return nice * base
}

/// Temperatura en grados enteros: "58 °C"; sin lectura → "—".
public func formatTemperature(_ celsius: Double?) -> String {
    guard let c = celsius, c.isFinite else { return "—" }
    return "\(Int(c.rounded())) °C"
}
