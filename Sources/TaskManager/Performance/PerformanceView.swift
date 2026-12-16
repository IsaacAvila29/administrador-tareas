import SwiftUI
import TaskManagerCore

enum CPUGraphMode: String {
    case overall, logical
}

struct PerformanceView: View {
    @Environment(SystemMonitor.self) private var monitor
    @State private var selection: ResourceID = .cpu

    var body: some View {
        HStack(spacing: 0) {
            ResourceList(selection: $selection)
                .frame(width: 205)
            Rectangle().fill(Theme.border).frame(width: 1)
            detail
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onChange(of: monitor.resources) { _, _ in selection = monitor.resolveSelection(selection) }
    }

    @ViewBuilder private var detail: some View {
        switch monitor.resolveSelection(selection) {
        case .cpu: CPUDetail()
        case .memory: MemoryDetail()
        case .disk(let id): DiskDetail(id: id)
        case .network(let id): NetworkDetail(id: id)
        case .gpu: GPUDetail()
        }
    }
}

extension CPUStaticInfo {
    var speedText: String {
        maxFrequencyGHz.map { String(format: "%.2f GHz", $0) } ?? "—"
    }
}
