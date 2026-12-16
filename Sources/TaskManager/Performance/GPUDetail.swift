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
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 18) {
                        StatBlock(label: "Uso", value: monitor.gpuUsage.map(formatPercent) ?? "—")
                        StatBlock(label: "Memoria en uso", value: monitor.gpuStats?.memoryInUse.map(formatBytes) ?? "—")
                    }
                    HStack(alignment: .top, spacing: 18) {
                        StatBlock(label: "Renderizado", value: monitor.gpuStats?.renderer.map(formatPercent) ?? "—")
                        StatBlock(label: "Tiler", value: monitor.gpuStats?.tiler.map(formatPercent) ?? "—")
                    }
                }
                Spacer(minLength: 0)
                InfoTable(rows: [
                    ("GPU", monitor.gpuName),
                    ("Memoria asignada", monitor.gpuStats?.memoryAllocated.map(formatBytes) ?? "—"),
                    ("Tipo de memoria", "Unificada (compartida)"),
                ])
            }
            .padding(.top, 8)
        }
    }
}
