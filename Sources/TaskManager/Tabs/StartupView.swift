import SwiftUI
import TaskManagerCore

extension StartupItem {
    var stateText: String { enabled.map { $0 ? "Habilitado" : "Deshabilitado" } ?? "—" }
    var pathText: String { path ?? "" }
}

struct StartupView: View {
    @Environment(SystemMonitor.self) private var monitor
    @State private var order = [KeyPathComparator(\StartupItem.name, comparator: .localizedStandard)]

    var body: some View {
        Group {
            if let items = monitor.startupItems {
                Table(items.sorted(using: order), sortOrder: $order) {
                    TableColumn("Nombre", value: \.name, comparator: .localizedStandard) { Text($0.name).lineLimit(1) }
                        .width(min: 160, ideal: 220)
                    TableColumn("Tipo", value: \.kind) { Text($0.kind) }.width(150)
                    TableColumn("Estado", value: \.stateText) { Text($0.stateText) }.width(90)
                    TableColumn("Ruta", value: \.pathText) { Text($0.pathText).lineLimit(1).truncationMode(.middle) }
                }
                .font(Theme.font(12))
                .tableStyle(.inset(alternatesRowBackgrounds: false))
            } else {
                LoadingText()
            }
        }
        .task { await monitor.loadStartupItems() }
    }
}
