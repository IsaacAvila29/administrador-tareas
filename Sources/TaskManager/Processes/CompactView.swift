import SwiftUI
import TaskManagerCore

/// Vista "Menos detalles": solo las apps abiertas.
struct CompactView: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(TaskKiller.self) private var killer
    @State private var selected: pid_t?

    var body: some View {
        let apps = monitor.processes.filter(\.isApp)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(apps) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: IconCache.shared.icon(for: app)).resizable().frame(width: 16, height: 16)
                        Text(app.name).font(Theme.font(12)).lineLimit(1)
                        Spacer()
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(selected == app.id ? Theme.selection : Color.white)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selected = app.id
                        let group = groupProcesses(monitor.processes).apps.first { $0.id == app.id }
                        killer.selection = KillTarget(name: app.name, pids: group?.allPIDs ?? [app.id])
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}
