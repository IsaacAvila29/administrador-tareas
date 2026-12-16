import SwiftUI
import TaskManagerCore

struct UsersView: View {
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                column("Usuario", top: "", leading: true).frame(maxWidth: .infinity, alignment: .leading)
                column("CPU", top: formatPercent(monitor.cpu.total)).frame(width: 80)
                column("Memoria", top: formatPercent(monitor.memory.usedPercent)).frame(width: 100)
            }
            .frame(height: 40)
            Rectangle().fill(Theme.border).frame(height: 1)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(monitor.users) { u in
                        HStack(spacing: 0) {
                            HStack(spacing: 6) {
                                Image(systemName: "person.crop.circle").foregroundStyle(Theme.secondaryText)
                                Text(u.fullName == u.id ? u.id : "\(u.fullName) (\(u.id))").lineLimit(1)
                            }
                            .padding(.leading, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(formatProcessCPU(u.cpuPercent))
                                .padding(.horizontal, 6)
                                .frame(width: 80, height: 26, alignment: .trailing)
                                .background(heatColor(u.cpuPercent / 100))
                            Text(formatProcessMemory(u.memoryBytes))
                                .padding(.horizontal, 6)
                                .frame(width: 100, height: 26, alignment: .trailing)
                                .background(heatColor(Double(u.memoryBytes) / Double(max(1, monitor.memory.total))))
                        }
                        .font(Theme.font(12))
                        .foregroundStyle(.black)
                    }
                }
            }
        }
    }

    private func column(_ title: String, top: String, leading: Bool = false) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 0) {
            Text(top).font(Theme.font(14))
            Text(title).font(Theme.font(12)).foregroundStyle(Theme.secondaryText)
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: leading ? .bottomLeading : .bottomTrailing)
        .padding(.bottom, 3)
    }
}
