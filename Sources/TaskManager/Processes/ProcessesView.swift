import AppKit
import SwiftUI
import TaskManagerCore

enum ProcessSort: Equatable {
    case name, cpu, memory, disk
}

/// Caché de íconos por pid/ruta (pedirlos en cada refresco es caro).
@MainActor
final class IconCache {
    static let shared = IconCache()
    private var cache: [String: NSImage] = [:]

    func icon(for p: ProcessSample) -> NSImage {
        let key = p.isApp ? "app:\(p.id)" : "path:\(p.path ?? "-")"
        if let i = cache[key] { return i }
        let img: NSImage
        if p.isApp, let app = NSRunningApplication(processIdentifier: p.id), let i = app.icon {
            img = i
        } else if let path = p.path {
            img = NSWorkspace.shared.icon(forFile: path)
        } else {
            img = NSWorkspace.shared.icon(for: .unixExecutable)
        }
        cache[key] = img
        return img
    }
}

/// Fondo amarillo de intensidad proporcional, como Windows.
func heatColor(_ fraction: Double) -> Color {
    let f = min(1, max(0, fraction.isFinite ? fraction : 0))
    return Theme.heat.opacity(0.7).overlay(Theme.heatStrong.opacity(f))
}

private extension Color {
    func overlay(_ top: Color) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .white
        let b = NSColor(top).usingColorSpace(.sRGB) ?? .clear
        let ba = b.alphaComponent
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x * (1 - ba) + y * ba }
        // Componer sobre blanco para que el resultado sea opaco.
        let aa = a.alphaComponent
        func onWhite(_ x: CGFloat) -> CGFloat { x * aa + (1 - aa) }
        return Color(.sRGB, red: mix(onWhite(a.redComponent), b.redComponent),
                     green: mix(onWhite(a.greenComponent), b.greenComponent),
                     blue: mix(onWhite(a.blueComponent), b.blueComponent))
    }
}

func formatProcessMemory(_ bytes: UInt64) -> String {
    String(format: "%.1f MB", Double(bytes) / 1_048_576)
}

func formatProcessDisk(_ bps: Double) -> String {
    let mb = bps / 1_048_576
    return mb < 0.05 ? "0 MB/s" : String(format: "%.1f MB/s", mb)
}

func formatProcessCPU(_ pct: Double) -> String {
    pct < 0.05 ? "0%" : String(format: "%.1f%%", pct)
}

struct ProcessesView: View {
    @Environment(SystemMonitor.self) private var monitor
    @Environment(TaskKiller.self) private var killer
    @State private var sort: ProcessSort = .name
    @State private var expanded: Set<pid_t> = []
    @State private var search = ""
    @State private var selected: pid_t?

    static let cpuW: CGFloat = 64, memW: CGFloat = 84, diskW: CGFloat = 76

    var body: some View {
        let groups = groupProcesses(monitor.processes)
        let apps = filtered(sorted(groups.apps))
        let background = filtered(sorted(groups.background))

        VStack(spacing: 0) {
            HStack {
                Spacer()
                TextField("Buscar", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .font(Theme.font(12))
                    .frame(width: 180)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            header
            Rectangle().fill(Theme.border).frame(height: 1)
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                    section("Aplicaciones", apps)
                    section("Procesos en segundo plano", background)
                }
            }
        }
        .onChange(of: monitor.processes.map(\.id)) { _, ids in
            if let s = selected, !ids.contains(s) { selected = nil; killer.selection = nil }
        }
    }

    // MARK: Encabezado

    private var header: some View {
        HStack(spacing: 0) {
            headerCell(top: "", title: "Nombre", key: .name, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            headerCell(top: formatPercent(monitor.cpu.total), title: "CPU", key: .cpu)
                .frame(width: Self.cpuW)
            headerCell(top: formatPercent(monitor.memory.usedPercent), title: "Memoria", key: .memory)
                .frame(width: Self.memW)
            headerCell(top: formatPercent(monitor.disks.map(\.activePercent).max() ?? 0), title: "Disco", key: .disk)
                .frame(width: Self.diskW)
        }
        .frame(height: 40)
    }

    private func headerCell(top: String, title: String, key: ProcessSort,
                            alignment: HorizontalAlignment = .trailing) -> some View {
        Button {
            sort = key
        } label: {
            VStack(alignment: alignment, spacing: 0) {
                HStack(spacing: 2) {
                    if sort == key && key != .name {
                        Image(systemName: "chevron.down").font(.system(size: 8))
                    }
                    Text(top).font(Theme.font(14))
                }
                Text(title).font(Theme.font(12)).foregroundStyle(Theme.secondaryText)
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: alignment == .leading ? .bottomLeading : .bottomTrailing)
            .padding(.horizontal, 6)
            .padding(.bottom, 3)
            .overlay(alignment: .trailing) { Rectangle().fill(Theme.lightBorder).frame(width: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Secciones y filas

    @ViewBuilder
    private func section(_ title: String, _ groups: [ProcessGroup]) -> some View {
        Text("\(title) (\(groups.count))")
            .font(Theme.font(13, weight: .semibold))
            .foregroundStyle(Color(hex: 0x1A5FB4))
            .padding(.leading, 8)
            .padding(.top, 10)
            .padding(.bottom, 4)
        ForEach(groups) { g in
            row(g.root, name: g.children.isEmpty ? g.root.name : "\(g.root.name) (\(g.children.count + 1))",
                cpu: g.cpuPercent, memory: g.memoryBytes, disk: g.diskBps, indent: 0,
                expandable: !g.children.isEmpty, target: KillTarget(name: g.root.name, pids: g.allPIDs))
            if expanded.contains(g.id) {
                ForEach(g.children) { c in
                    row(c, name: c.name, cpu: c.cpuPercent, memory: c.memoryBytes, disk: c.diskBps, indent: 1,
                        expandable: false, target: KillTarget(name: c.name, pids: [c.id]))
                }
            }
        }
    }

    private func row(_ p: ProcessSample, name: String, cpu: Double, memory: UInt64, disk: Double, indent: Int,
                     expandable: Bool, target: KillTarget) -> some View {
        let isSelected = selected == p.id
        return HStack(spacing: 0) {
            HStack(spacing: 4) {
                Group {
                    if expandable {
                        Image(systemName: expanded.contains(p.id) ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .onTapGesture { toggle(p.id) }
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 12)
                Image(nsImage: IconCache.shared.icon(for: p)).resizable().frame(width: 16, height: 16)
                Text(name).lineLimit(1).truncationMode(.tail)
            }
            .padding(.leading, 6 + CGFloat(indent) * 22)
            .frame(maxWidth: .infinity, alignment: .leading)

            cell(p.accessible ? formatProcessCPU(cpu) : "—", heat: cpu / 100, width: Self.cpuW)
            cell(p.accessible ? formatProcessMemory(memory) : "—",
                 heat: Double(memory) / Double(max(1, monitor.memory.total)) * 10, width: Self.memW)
            cell(p.accessible ? formatProcessDisk(disk) : "—", heat: disk / 10_485_760, width: Self.diskW)
        }
        .font(Theme.font(12))
        .foregroundStyle(.black)
        .frame(height: 24)
        .background(isSelected ? Theme.selection : Color.white)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if expandable { toggle(p.id) } }
        .onTapGesture {
            selected = p.id
            killer.selection = target
        }
        .contextMenu {
            Button("Finalizar tarea") {
                killer.selection = target
                killer.endSelected()
            }
            if let path = p.path {
                Button("Abrir ubicación del archivo") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
        }
    }

    private func cell(_ text: String, heat: Double, width: CGFloat) -> some View {
        Text(text)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(width: width, height: 24, alignment: .trailing)
            .background(heatColor(heat))
    }

    private func toggle(_ id: pid_t) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    // MARK: Orden y búsqueda

    private func sorted(_ groups: [ProcessGroup]) -> [ProcessGroup] {
        func less(_ a: ProcessSample, _ b: ProcessSample) -> Bool {
            a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        let byKey: (ProcessGroup, ProcessGroup) -> Bool
        switch sort {
        case .name: byKey = { less($0.root, $1.root) }
        case .cpu: byKey = { $0.cpuPercent != $1.cpuPercent ? $0.cpuPercent > $1.cpuPercent : less($0.root, $1.root) }
        case .memory: byKey = { $0.memoryBytes != $1.memoryBytes ? $0.memoryBytes > $1.memoryBytes : less($0.root, $1.root) }
        case .disk: byKey = { $0.diskBps != $1.diskBps ? $0.diskBps > $1.diskBps : less($0.root, $1.root) }
        }
        return groups.sorted(by: byKey).map { g in
            var g = g
            g.children.sort { a, b in
                switch sort {
                case .name: return less(a, b)
                case .cpu: return a.cpuPercent > b.cpuPercent
                case .memory: return a.memoryBytes > b.memoryBytes
                case .disk: return a.diskBps > b.diskBps
                }
            }
            return g
        }
    }

    private func filtered(_ groups: [ProcessGroup]) -> [ProcessGroup] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return groups }
        return groups.compactMap { g in
            let rootMatch = g.root.name.localizedCaseInsensitiveContains(q)
            let kids = g.children.filter { $0.name.localizedCaseInsensitiveContains(q) }
            guard rootMatch || !kids.isEmpty else { return nil }
            var g = g
            if !rootMatch { g.children = kids }
            return g
        }
    }
}
