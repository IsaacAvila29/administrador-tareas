import SwiftUI
import TaskManagerCore

struct NetworkDetail: View {
    let id: String
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        if let n = monitor.networks.first(where: { $0.id == id }) {
            let h = monitor.networkHistories[id]
            let scale = niceCeiling(max(h?.primary.maxValue ?? 0, h?.secondary.maxValue ?? 0, 100_000))
            VStack(alignment: .leading, spacing: 6) {
                DetailHeader(title: n.displayName, subtitle: n.adapterName)
                GraphCaption(leading: "Rendimiento", trailing: formatBitRate(scale))
                UsageGraph(values: h?.primary.values ?? [], secondary: h?.secondary.values,
                           maxValue: scale, color: Theme.network)
                    .frame(maxHeight: .infinity)
                GraphCaption(leading: "60 segundos   — recibir   ┄ enviar", trailing: "0")

                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        StatBlock(label: "Enviar", value: formatBitRate(n.sendBps))
                        StatBlock(label: "Recibir", value: formatBitRate(n.receiveBps))
                    }
                    Spacer(minLength: 0)
                    InfoTable(rows: [
                        ("Nombre del adaptador", n.adapterName),
                        ("Interfaz", n.id),
                        ("Tipo de conexión", n.kind),
                        ("Dirección IPv4", n.ipv4 ?? "—"),
                        ("Dirección IPv6", n.ipv6 ?? "—"),
                    ])
                }
                .padding(.top, 8)
            }
        }
    }
}
