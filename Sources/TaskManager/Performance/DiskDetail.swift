import SwiftUI
import TaskManagerCore

struct DiskDetail: View {
    let id: String
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        if let d = monitor.disks.first(where: { $0.id == id }) {
            let transfer = monitor.diskTransferHistories[id]
            let scale = niceCeiling(max(transfer?.primary.maxValue ?? 0, transfer?.secondary.maxValue ?? 0))
            VStack(alignment: .leading, spacing: 6) {
                DetailHeader(title: d.name, subtitle: d.model ?? "")
                GraphCaption(leading: "Tiempo activo", trailing: "100%")
                UsageGraph(values: monitor.diskHistories[id]?.values ?? [], color: Theme.disk)
                    .frame(maxHeight: .infinity)
                GraphCaption(leading: "60 segundos", trailing: "0")
                GraphCaption(leading: "Velocidad de transferencia de disco", trailing: formatByteRate(scale))
                UsageGraph(values: transfer?.primary.values ?? [], secondary: transfer?.secondary.values,
                           maxValue: scale, color: Theme.disk)
                    .frame(maxHeight: .infinity)
                GraphCaption(leading: "60 segundos   — lectura   ┄ escritura", trailing: "0")
                if let pct = d.storageUsedPercent, let used = d.storageUsed, let total = d.storageTotal {
                    GraphCaption(leading: "Almacenamiento", trailing: "\(formatBytes(used)) de \(formatBytes(total))")
                        .padding(.top, 4)
                    StorageBar(fraction: pct / 100).frame(height: 16)
                }

                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 18) {
                            StatBlock(label: "Tiempo activo", value: formatPercent(d.activePercent))
                            StatBlock(label: "Almacenamiento usado", value: d.storageUsedPercent.map(formatPercent) ?? "—")
                        }
                        HStack(alignment: .top, spacing: 18) {
                            StatBlock(label: "Velocidad de lectura", value: formatByteRate(d.readBps))
                            StatBlock(label: "Velocidad de escritura", value: formatByteRate(d.writeBps))
                        }
                    }
                    Spacer(minLength: 0)
                    InfoTable(rows: [
                        ("Capacidad", formatBytes(d.capacity)),
                        ("Espacio usado", d.storageUsed.map(formatBytes) ?? "—"),
                        ("Disponible", d.storageTotal.flatMap { t in d.storageUsed.map { formatBytes(t - min(t, $0)) } } ?? "—"),
                        ("Tipo", d.isSSD ? "SSD" : "Disco"),
                        ("Ubicación", d.isInternal ? "Interno" : "Externo"),
                        ("Dispositivo", d.id),
                    ])
                }
                .padding(.top, 8)
            }
        }
    }
}

/// Barra de ocupación del disco (verde; se vuelve roja por encima del 90% como en el Explorador de Windows).
struct StorageBar: View {
    let fraction: Double

    var body: some View {
        let color = fraction > 0.9 ? Color(hex: 0xDA2626) : Color(hex: 0x26A0DA)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color(hex: 0xE6E6E6))
                Rectangle().fill(color).frame(width: geo.size.width * CGFloat(min(1, max(0, fraction))))
            }
            .overlay(Rectangle().stroke(Color(hex: 0xBCBCBC), lineWidth: 1))
        }
    }
}
