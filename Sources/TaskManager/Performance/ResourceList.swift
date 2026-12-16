import SwiftUI
import TaskManagerCore

struct ResourceList: View {
    @Binding var selection: ResourceID
    @Environment(SystemMonitor.self) private var monitor

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(monitor.resources, id: \.self) { id in
                    row(id)
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.automatic)
    }

    @ViewBuilder private func row(_ id: ResourceID) -> some View {
        let selected = monitor.resolveSelection(selection) == id
        Button {
            selection = id
        } label: {
            HStack(alignment: .top, spacing: 10) {
                graph(id)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title(id)).font(Theme.font(15)).lineLimit(1)
                    ForEach(subtitles(id), id: \.self) { line in
                        Text(line).font(Theme.font(12)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                .foregroundStyle(.black)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(selected ? Theme.selection : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private func graph(_ id: ResourceID) -> some View {
        switch id {
        case .cpu:
            MiniGraph(values: monitor.cpuHistory.values, color: Theme.cpu)
        case .memory:
            MiniGraph(values: monitor.memoryHistory.values, color: Theme.memory)
        case .disk(let d):
            MiniGraph(values: monitor.diskHistories[d]?.values ?? [], color: Theme.disk)
        case .network(let n):
            let h = monitor.networkHistories[n]
            MiniGraph(values: h?.primary.values ?? [], secondary: h?.secondary.values, color: Theme.network,
                      maxValue: nil)
        case .gpu:
            MiniGraph(values: monitor.gpuHistory.values, color: Theme.gpu)
        }
    }

    private func title(_ id: ResourceID) -> String {
        switch id {
        case .cpu: return "CPU"
        case .memory: return "Memoria"
        case .disk(let d): return monitor.disks.first { $0.id == d }.map { "Disco \($0.index)" } ?? "Disco"
        case .network(let n): return monitor.networks.first { $0.id == n }?.displayName ?? n
        case .gpu: return "GPU 0"
        }
    }

    private func subtitles(_ id: ResourceID) -> [String] {
        switch id {
        case .cpu:
            return ["\(formatPercent(monitor.cpu.total)) \(monitor.cpuInfo.speedText)"]
        case .memory:
            let m = monitor.memory
            let gb = { (b: UInt64) in String(format: "%.1f", Double(b) / 1_073_741_824) }
            return ["\(gb(m.used))/\(gb(m.total)) GB (\(formatPercent(m.usedPercent)))"]
        case .disk(let d):
            guard let disk = monitor.disks.first(where: { $0.id == d }) else { return [] }
            var lines: [String] = []
            if let v = disk.volumeName { lines.append("(\(v))") }
            let kind = disk.isSSD ? "SSD" : (disk.isInternal ? "Interno" : "Externo")
            lines.append(disk.storageUsedPercent.map { "\(kind) · \(formatPercent($0)) lleno" } ?? kind)
            lines.append(formatPercent(disk.activePercent))
            return lines
        case .network(let n):
            guard let net = monitor.networks.first(where: { $0.id == n }) else { return [] }
            return [net.id, "E: \(shortRate(net.sendBps)) R: \(formatBitRate(net.receiveBps))"]
        case .gpu:
            var lines = [monitor.gpuName, monitor.gpuUsage.map(formatPercent) ?? "—"]
            if let mem = monitor.gpuStats?.memoryInUse { lines[1] += " · \(formatBytes(mem))" }
            return lines
        }
    }

    /// Como Windows: "E: 56.0 R: 216 Kbps" — el valor de envío sin unidad si comparte la de recepción.
    private func shortRate(_ bps: Double) -> String {
        let s = formatBitRate(bps)
        return s.hasSuffix(" Kbps") ? String(s.dropLast(5)) : s
    }
}
