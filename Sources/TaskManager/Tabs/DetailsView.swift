import SwiftUI
import TaskManagerCore

extension ProcessSample {
    var descriptorsSort: Int { fileDescriptors ?? -1 }
    var cpuSort: Double { accessible ? cpuPercent : -1 }
}

private let kFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.maximumFractionDigits = 0
    return f
}()

struct DetailsView: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(TaskKiller.self) private var killer
    @State private var selection: pid_t?
    @State private var order = [KeyPathComparator(\ProcessSample.name, comparator: .localizedStandard)]

    var body: some View {
        Table(monitor.processes.sorted(using: order), selection: $selection, sortOrder: $order) {
            TableColumn("Nombre", value: \.name, comparator: .localizedStandard) { p in
                HStack(spacing: 4) {
                    Image(nsImage: IconCache.shared.icon(for: p)).resizable().frame(width: 16, height: 16)
                    Text(p.name).lineLimit(1)
                }
            }
            .width(min: 140, ideal: 180)
            TableColumn("PID", value: \.id) { Text("\($0.id)") }.width(56)
            TableColumn("Estado") { (_: ProcessSample) in Text("En ejecución") }.width(84)
            TableColumn("Usuario", value: \.user) { Text($0.user) }.width(90)
            TableColumn("CPU", value: \.cpuSort) { p in
                Text(p.accessible ? String(format: "%02d", Int(p.cpuPercent.rounded())) : "—")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(44)
            TableColumn("Memoria", value: \.memoryBytes) { p in
                Text(p.accessible ? "\(kFormatter.string(from: NSNumber(value: p.memoryBytes / 1024)) ?? "0") K" : "—")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(96)
            TableColumn("Hilos", value: \.threads) { p in
                Text(p.threads > 0 ? "\(p.threads)" : "—").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(50)
            TableColumn("Descriptores", value: \.descriptorsSort) { p in
                Text(p.fileDescriptors.map(String.init) ?? "—").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(80)
            TableColumn("Arquitectura", value: \.architecture) { Text($0.architecture) }.width(80)
        }
        .font(Theme.font(12))
        .tableStyle(.inset(alternatesRowBackgrounds: false))
        .onChange(of: selection) { _, pid in
            killer.selection = pid.flatMap { id in
                monitor.processes.first { $0.id == id }.map { KillTarget(name: $0.name, pids: [id]) }
            }
        }
    }
}
