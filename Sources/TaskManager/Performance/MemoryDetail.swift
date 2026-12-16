import SwiftUI
import TaskManagerCore

struct MemoryDetail: View {
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        let m = monitor.memory
        VStack(alignment: .leading, spacing: 6) {
            DetailHeader(title: "Memoria", subtitle: formatBytes(m.total))
            GraphCaption(leading: "Uso de memoria", trailing: formatBytes(m.total))
            UsageGraph(values: monitor.memoryHistory.values, color: Theme.memory)
                .frame(maxHeight: .infinity)
            GraphCaption(leading: "60 segundos", trailing: "0")

            Text("Composición de memoria").font(Theme.font(11)).foregroundStyle(Theme.secondaryText)
                .padding(.top, 4)
            CompositionBar(memory: m).frame(height: 34)

            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 24) {
                        StatBlock(label: "En uso (comprimida)", value: "\(formatBytes(m.used)) (\(formatBytes(m.compressed)))")
                        StatBlock(label: "Disponible", value: formatBytes(m.available))
                    }
                    HStack(alignment: .top, spacing: 24) {
                        StatBlock(label: "Presión de memoria", value: m.pressurePercent.map(formatPercent) ?? "—")
                        StatBlock(label: "Swap usado", value: formatBytes(m.swapUsed))
                    }
                }
                Spacer(minLength: 0)
                InfoTable(rows: [
                    ("Memoria de apps", formatBytes(m.appMemory)),
                    ("Cableada", formatBytes(m.wired)),
                    ("Comprimida", formatBytes(m.compressed)),
                    ("En caché", formatBytes(m.cached)),
                    ("Libre", formatBytes(m.free)),
                    ("Swap total", formatBytes(m.swapTotal)),
                ])
            }
            .padding(.top, 8)
        }
    }
}

private struct CompositionBar: View {
    let memory: MemoryStats

    var body: some View {
        let parts: [(String, UInt64, Double)] = [
            ("Memoria de apps", memory.appMemory, 0.45),
            ("Cableada", memory.wired, 0.6),
            ("Comprimida", memory.compressed, 0.3),
            ("En caché", memory.cached, 0.12),
        ]
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(parts, id: \.0) { part in
                    let w = memory.total == 0 ? 0 : geo.size.width * CGFloat(Double(part.1) / Double(memory.total))
                    Rectangle()
                        .fill(Theme.memory.opacity(part.2))
                        .overlay(alignment: .trailing) { Rectangle().fill(Theme.memory).frame(width: 1) }
                        .frame(width: max(0, w))
                        .help("\(part.0): \(formatBytes(part.1))")
                }
                Rectangle().fill(Color.white).help("Libre / disponible: \(formatBytes(memory.available))")
            }
            .overlay(Rectangle().stroke(Theme.memory, lineWidth: 1))
        }
    }
}
