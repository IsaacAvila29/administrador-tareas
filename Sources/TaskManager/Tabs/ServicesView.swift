import SwiftUI
import TaskManagerCore

extension ServiceEntry {
    var pidSort: Int { pid ?? -1 }
    var exitSort: Int { lastExitStatus ?? 0 }
}

struct ServicesView: View {
    @Environment(SystemMonitor.self) private var monitor
    @State private var order = [KeyPathComparator(\ServiceEntry.id, comparator: .localizedStandard)]

    var body: some View {
        Group {
            if let services = monitor.services {
                Table(services.sorted(using: order), sortOrder: $order) {
                    TableColumn("Nombre", value: \.id, comparator: .localizedStandard) { Text($0.id).lineLimit(1) }
                        .width(min: 200, ideal: 300)
                    TableColumn("PID", value: \.pidSort) { s in Text(s.pid.map(String.init) ?? "") }.width(60)
                    TableColumn("Estado", value: \.status) { Text($0.status) }.width(90)
                    TableColumn("Último código de salida", value: \.exitSort) { s in
                        Text(s.lastExitStatus.map(String.init) ?? "")
                    }
                    .width(140)
                }
                .font(Theme.font(12))
                .tableStyle(.inset(alternatesRowBackgrounds: false))
            } else {
                LoadingText()
            }
        }
        .task { await monitor.loadServices() }
    }
}

struct LoadingText: View {
    var body: some View {
        Text("Cargando…")
            .font(Theme.font(12))
            .foregroundStyle(Theme.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
