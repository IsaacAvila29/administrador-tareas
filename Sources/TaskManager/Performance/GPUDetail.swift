import SwiftUI
import TaskManagerCore

struct GPUDetail: View {
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DetailHeader(title: "GPU", subtitle: monitor.gpuName)
            GraphCaption(leading: "Uso de GPU", trailing: "100%")
            UsageGraph(values: monitor.gpuHistory.values, color: Theme.gpu)
                .frame(maxHeight: .infinity)
            GraphCaption(leading: "60 segundos", trailing: "0")
            HStack(alignment: .top) {
                StatBlock(label: "Uso", value: monitor.gpuUsage.map(formatPercent) ?? "—")
                Spacer()
                InfoTable(rows: [("GPU", monitor.gpuName), ("Memoria", "Compartida con el sistema")])
            }
            .padding(.top, 8)
        }
    }
}
