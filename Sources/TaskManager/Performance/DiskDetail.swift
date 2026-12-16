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

                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        StatBlock(label: "Tiempo activo", value: formatPercent(d.activePercent))
                        HStack(alignment: .top, spacing: 24) {
                            StatBlock(label: "Velocidad de lectura", value: formatByteRate(d.readBps))
                            StatBlock(label: "Velocidad de escritura", value: formatByteRate(d.writeBps))
                        }
                    }
                    Spacer(minLength: 0)
                    InfoTable(rows: [
                        ("Capacidad", formatBytes(d.capacity)),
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
