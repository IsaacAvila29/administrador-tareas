import SwiftUI
import TaskManagerCore

struct CPUDetail: View {
    @Environment(SystemMonitor.self) private var monitor
    @AppStorage("cpuGraphMode") private var mode = CPUGraphMode.logical

    var body: some View {
        let info = monitor.cpuInfo
        VStack(alignment: .leading, spacing: 6) {
            DetailHeader(title: "CPU", subtitle: info.brand)
            GraphCaption(leading: "% de uso en 60 segundos", trailing: "100%")
            graphs
                .frame(maxHeight: .infinity)
                .contextMenu {
                    Picker("Cambiar gráfica a", selection: $mode) {
                        Text("Gráfica general").tag(CPUGraphMode.overall)
                        Text("Procesadores lógicos").tag(CPUGraphMode.logical)
                    }
                }
            if mode == .overall { GraphCaption(leading: "60 segundos", trailing: "0") }

            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 18) {
                        StatBlock(label: "Uso", value: formatPercent(monitor.cpu.total))
                        StatBlock(label: "Velocidad", value: info.speedText)
                        StatBlock(label: "Temperatura", value: formatTemperature(monitor.cpuTemperature))
                    }
                    HStack(alignment: .top, spacing: 18) {
                        StatBlock(label: "Procesos", value: "\(monitor.processCount)")
                        StatBlock(label: "Hilos", value: "\(monitor.threadCount)")
                        StatBlock(label: "Descriptores", value: "\(monitor.descriptorCount)")
                    }
                    StatBlock(label: "Tiempo activo", value: formatUptime(monitor.uptime))
                }
                Spacer(minLength: 0)
                InfoTable(rows: [
                    ("Velocidad máxima", info.speedText),
                    ("Sockets", "\(info.sockets)"),
                    ("Núcleos", coresText(info)),
                    ("Procesadores lógicos", "\(info.logicalCores)"),
                    ("Virtualización", info.virtualization ? "Habilitado" : "Deshabilitado"),
                    ("Caché L1", info.l1Cache.map(formatBytes) ?? "—"),
                    ("Caché L2", info.l2Cache.map(formatBytes) ?? "—"),
                    ("Caché L3", info.l3Cache.map(formatBytes) ?? "—"),
                ])
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder private var graphs: some View {
        let cores = monitor.coreHistories
        if mode == .overall || cores.isEmpty {
            UsageGraph(values: monitor.cpuHistory.values, color: Theme.cpu)
        } else {
            let cols = columns(for: cores.count)
            let rows = Int((Double(cores.count) / Double(cols)).rounded(.up))
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<rows, id: \.self) { r in
                    GridRow {
                        ForEach(0..<cols, id: \.self) { c in
                            let i = r * cols + c
                            if i < cores.count {
                                UsageGraph(values: cores[i].values, color: Theme.cpu, label: coreLabel(i))
                            } else {
                                Color.clear
                            }
                        }
                    }
                }
            }
        }
    }

    private func columns(for n: Int) -> Int {
        n <= 2 ? n : n <= 4 ? 2 : n <= 16 ? 4 : Int(Double(n).squareRoot().rounded(.up))
    }

    /// En Apple Silicon los primeros núcleos lógicos son los de eficiencia.
    private func coreLabel(_ i: Int) -> String? {
        let e = monitor.cpuInfo.efficiencyCores
        guard e > 0 else { return nil }
        return i < e ? "E\(i + 1)" : "P\(i - e + 1)"
    }

    private func coresText(_ i: CPUStaticInfo) -> String {
        i.efficiencyCores > 0
            ? "\(i.physicalCores) (\(i.performanceCores)P + \(i.efficiencyCores)E)"
            : "\(i.physicalCores)"
    }
}
