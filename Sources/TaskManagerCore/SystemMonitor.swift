import Foundation
import Observation

public enum RefreshSpeed: String, CaseIterable, Sendable {
    case high, normal, low, paused

    public var interval: TimeInterval? {
        switch self {
        case .high: return 0.5
        case .normal: return 1
        case .low: return 4
        case .paused: return nil
        }
    }

    public var label: String {
        switch self {
        case .high: return "Alta"
        case .normal: return "Normal"
        case .low: return "Baja"
        case .paused: return "Pausada"
        }
    }
}

public enum ResourceID: Hashable, Sendable {
    case cpu, memory, disk(String), network(String), gpu
}

public struct DualHistory: Sendable, Equatable {
    public var primary = RingHistory()
    public var secondary = RingHistory()
    public init() {}
}

struct Snapshot: Sendable {
    var cpu = CPUSample()
    var cpuTemperature: Double?
    var memory = MemoryStats()
    var disks: [DiskSample] = []
    var networks: [NetworkSample] = []
    var gpu: Double?
    var gpuStats: GPUStats?
    var processes: [ProcessSample] = []
    var processCount = 0
    var threadCount = 0
    var descriptorCount = 0
    var uptime: TimeInterval = 0
}

actor SamplerEngine {
    private let cpu = CPUSampler()
    private let memory = MemorySampler()
    private let disk = DiskSampler()
    private let network = NetworkSampler()
    private let gpu = GPUSampler()
    private let temperature = TemperatureSampler()
    private let processes = ProcessSampler()
    private var last: UInt64 = 0

    nonisolated let gpuName: String

    init() { gpuName = GPUSampler.readName() ?? (sysctlString("machdep.cpu.brand_string") ?? "GPU") }

    func take(nominalInterval: TimeInterval) -> Snapshot {
        let now = DispatchTime.now().uptimeNanoseconds
        let interval = last == 0 ? nominalInterval : Double(now - last) / 1e9
        last = now
        var s = Snapshot()
        s.cpu = cpu.sample()
        s.cpuTemperature = temperature.sample()
        s.memory = memory.sample()
        s.disks = disk.sample(interval: interval)
        s.networks = network.sample(interval: interval)
        s.gpuStats = gpu.stats()
        s.gpu = s.gpuStats?.utilization
        s.processes = processes.sample(interval: interval)
        s.processCount = processes.processCount
        s.threadCount = processes.totalThreads
        s.descriptorCount = processes.totalDescriptors
        s.uptime = systemUptime()
        return s
    }
}

@MainActor
@Observable
public final class SystemMonitor {
    public var speed: RefreshSpeed {
        didSet {
            UserDefaults.standard.set(speed.rawValue, forKey: "refreshSpeed")
            if oldValue != speed, running { restart() }
        }
    }

    public let cpuInfo: CPUStaticInfo
    public let gpuName: String
    public private(set) var cpu = CPUSample()
    public private(set) var cpuTemperature: Double?
    public private(set) var cpuHistory = RingHistory()
    public private(set) var coreHistories: [RingHistory] = []
    public private(set) var memory = MemoryStats()
    public private(set) var memoryHistory = RingHistory()
    public private(set) var disks: [DiskSample] = []
    public private(set) var diskHistories: [String: RingHistory] = [:]
    public private(set) var diskTransferHistories: [String: DualHistory] = [:]  // lectura / escritura
    public private(set) var networks: [NetworkSample] = []
    public private(set) var networkHistories: [String: DualHistory] = [:]       // recibir / enviar
    public private(set) var gpuUsage: Double?
    public private(set) var gpuStats: GPUStats?
    public private(set) var gpuHistory = RingHistory()
    public private(set) var gpuAvailable = false
    public private(set) var processes: [ProcessSample] = []
    public private(set) var processCount = 0
    public private(set) var threadCount = 0
    public private(set) var descriptorCount = 0
    public private(set) var uptime: TimeInterval = 0

    public private(set) var services: [ServiceEntry]?
    public private(set) var startupItems: [StartupItem]?
    public private(set) var users: [UserSession] = []
    private var loggedIn: [String] = []

    @ObservationIgnored private let engine: SamplerEngine?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var running = false

    public init() {
        let raw = UserDefaults.standard.string(forKey: "refreshSpeed") ?? ""
        speed = RefreshSpeed(rawValue: raw) ?? .normal
        cpuInfo = CPUStaticInfo.read()
        let e = SamplerEngine()
        engine = e
        gpuName = e.gpuName
        coreHistories = Array(repeating: RingHistory(), count: max(1, cpuInfo.logicalCores))
    }

    /// Para tests: sin muestreadores reales.
    init(testing: Bool) {
        speed = .paused
        cpuInfo = .empty
        gpuName = "GPU"
        engine = nil
    }

    public var resources: [ResourceID] {
        var r: [ResourceID] = [.cpu, .memory]
        r += disks.map { .disk($0.id) }
        r += networks.map { .network($0.id) }
        if gpuAvailable { r.append(.gpu) }
        return r
    }

    public func resolveSelection(_ current: ResourceID) -> ResourceID {
        resources.contains(current) ? current : .cpu
    }

    public func start() {
        running = true
        restart()
        Task { await loadUsers() }
    }

    public func stop() {
        running = false
        loop?.cancel()
        loop = nil
    }

    public func refreshNow() {
        guard let engine else { return }
        let nominal = speed.interval ?? 1
        Task {
            let s = await engine.take(nominalInterval: nominal)
            self.apply(s)
        }
    }

    private func restart() {
        loop?.cancel()
        guard let engine, let interval = speed.interval else { loop = nil; return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let s = await engine.take(nominalInterval: interval)
                guard !Task.isCancelled else { break }
                self?.apply(s)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1e9))
            }
        }
    }

    func apply(_ s: Snapshot) {
        cpu = s.cpu
        cpuTemperature = s.cpuTemperature
        cpuHistory.append(s.cpu.total)
        if coreHistories.count != s.cpu.perCore.count {
            coreHistories = Array(repeating: RingHistory(), count: s.cpu.perCore.count)
        }
        for (i, v) in s.cpu.perCore.enumerated() { coreHistories[i].append(v) }

        memory = s.memory
        memoryHistory.append(s.memory.usedPercent)

        disks = s.disks
        let diskIDs = Set(s.disks.map(\.id))
        diskHistories = diskHistories.filter { diskIDs.contains($0.key) }
        diskTransferHistories = diskTransferHistories.filter { diskIDs.contains($0.key) }
        for d in s.disks {
            diskHistories[d.id, default: RingHistory()].append(d.activePercent)
            diskTransferHistories[d.id, default: DualHistory()].primary.append(d.readBps)
            diskTransferHistories[d.id, default: DualHistory()].secondary.append(d.writeBps)
        }

        networks = s.networks
        let netIDs = Set(s.networks.map(\.id))
        networkHistories = networkHistories.filter { netIDs.contains($0.key) }
        for n in s.networks {
            networkHistories[n.id, default: DualHistory()].primary.append(n.receiveBps)
            networkHistories[n.id, default: DualHistory()].secondary.append(n.sendBps)
        }

        gpuUsage = s.gpu
        gpuStats = s.gpuStats
        if let g = s.gpu { gpuAvailable = true; gpuHistory.append(g) } else if gpuAvailable { gpuHistory.append(0) }

        processes = s.processes
        processCount = s.processCount
        threadCount = s.threadCount
        descriptorCount = s.descriptorCount
        uptime = s.uptime
        if !loggedIn.isEmpty { users = makeUserSessions(processes: s.processes, loggedIn: loggedIn) }
    }

    public func loadServices() async {
        services = await Task.detached { readServices() }.value
    }

    public func loadStartupItems() async {
        startupItems = await Task.detached { readStartupItems() }.value
    }

    public func loadUsers() async {
        loggedIn = await Task.detached { loggedInUsers() }.value
        users = makeUserSessions(processes: processes, loggedIn: loggedIn)
    }
}
