import AppKit
import Darwin
import Foundation

public struct ProcessSample: Sendable, Identifiable, Equatable {
    public var id: pid_t
    public var parentPID: pid_t
    public var name: String
    public var path: String?
    public var user: String
    public var cpuPercent: Double
    public var memoryBytes: UInt64
    public var threads: Int
    public var fileDescriptors: Int?
    public var diskReadBps: Double
    public var diskWriteBps: Double
    public var architecture: String
    public var isApp: Bool
    public var bundleID: String?
    public var appPID: pid_t?
    /// false si macOS no deja leer CPU/memoria de este proceso (de otro usuario o protegido).
    public var accessible: Bool

    public init(id: pid_t, parentPID: pid_t = 0, name: String, path: String? = nil, user: String = "",
                cpuPercent: Double = 0, memoryBytes: UInt64 = 0, threads: Int = 0, fileDescriptors: Int? = nil,
                diskReadBps: Double = 0, diskWriteBps: Double = 0, architecture: String = "Apple",
                isApp: Bool = false, bundleID: String? = nil, appPID: pid_t? = nil, accessible: Bool = true) {
        self.id = id; self.parentPID = parentPID; self.name = name; self.path = path; self.user = user
        self.cpuPercent = cpuPercent; self.memoryBytes = memoryBytes; self.threads = threads
        self.fileDescriptors = fileDescriptors; self.diskReadBps = diskReadBps; self.diskWriteBps = diskWriteBps
        self.architecture = architecture; self.isApp = isApp; self.bundleID = bundleID; self.appPID = appPID
        self.accessible = accessible
    }

    public var diskBps: Double { diskReadBps + diskWriteBps }
}

/// CPU % de toda la máquina (100% = todos los núcleos lógicos). Sin previa → 0.
public func processCPUPercent(previousCPUTimeNs: UInt64?, currentCPUTimeNs: UInt64, interval: TimeInterval,
                              logicalCores: Int) -> Double {
    guard let p = previousCPUTimeNs, currentCPUTimeNs >= p, interval > 0, logicalCores > 0 else { return 0 }
    let pct = Double(currentCPUTimeNs - p) / (interval * 1e9 * Double(logicalCores)) * 100
    return min(100, max(0, pct))
}

public struct ProcessGroup: Sendable, Identifiable, Equatable {
    public var id: pid_t
    public var root: ProcessSample
    public var children: [ProcessSample]
    public var cpuPercent: Double
    public var memoryBytes: UInt64
    public var diskBps: Double

    public var allPIDs: [pid_t] { [root.id] + children.map(\.id) }
}

public func groupProcesses(_ all: [ProcessSample]) -> (apps: [ProcessGroup], background: [ProcessGroup]) {
    let appIDs = Set(all.filter(\.isApp).map(\.id))
    var children: [pid_t: [ProcessSample]] = [:]
    var background: [ProcessGroup] = []
    for p in all where !p.isApp {
        if let a = p.appPID, appIDs.contains(a) {
            children[a, default: []].append(p)
        } else {
            background.append(ProcessGroup(id: p.id, root: p, children: [], cpuPercent: p.cpuPercent,
                                           memoryBytes: p.memoryBytes, diskBps: p.diskBps))
        }
    }
    let apps = all.filter(\.isApp).map { app -> ProcessGroup in
        let kids = children[app.id] ?? []
        return ProcessGroup(id: app.id, root: app, children: kids,
                            cpuPercent: min(100, kids.reduce(app.cpuPercent) { $0 + $1.cpuPercent }),
                            memoryBytes: kids.reduce(app.memoryBytes) { $0 + $1.memoryBytes },
                            diskBps: kids.reduce(app.diskBps) { $0 + $1.diskBps })
    }
    return (apps, background)
}

public enum TerminateError: Error, Equatable {
    case accessDenied, notFound, other(Int32)

    public var message: String {
        switch self {
        case .accessDenied: return "Acceso denegado"
        case .notFound: return "El proceso ya no existe"
        case .other(let e): return String(cString: strerror(e))
        }
    }
}

public func terminate(pid: pid_t, force: Bool) -> Result<Void, TerminateError> {
    guard pid > 0 else { return .failure(.notFound) }
    if kill(pid, force ? SIGKILL : SIGTERM) == 0 { return .success(()) }
    switch errno {
    case EPERM: return .failure(.accessDenied)
    case ESRCH: return .failure(.notFound)
    default: return .failure(.other(errno))
    }
}

/// Número real de descriptores abiertos. Con buffer nulo xnu solo da una pista de tamaño (≥ 20 de más),
/// así que se pide la lista y se cuentan las entradas devueltas.
public func descriptorCount(pid: pid_t) -> Int? {
    let hint = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
    guard hint > 0 else { return nil }
    let stride = MemoryLayout<proc_fdinfo>.stride
    var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(hint) / stride + 1)
    let got = fds.withUnsafeMutableBytes { proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count)) }
    guard got > 0 else { return nil }
    return Int(got) / stride
}

/// True si el pid ya no es el mismo proceso que se cacheó (exec a otro binario o pid reutilizado).
public func processIdentityChanged(cachedComm: String, cachedStart: UInt64, comm: String, start: UInt64) -> Bool {
    cachedComm != comm || cachedStart != start
}

public func isProcessAlive(_ pid: pid_t) -> Bool {
    kill(pid, 0) == 0 || errno == EPERM
}

// MARK: - Sampler

private typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t

public final class ProcessSampler: @unchecked Sendable {
    private struct Prev { var cpuNs: UInt64; var diskRead: UInt64; var diskWrite: UInt64; var start: UInt64 }
    private struct Static { var name: String; var path: String?; var arch: String; var user: String
                            var comm: String; var start: UInt64 }

    private struct AppInfo { var isRegular: Bool; var name: String?; var bundleID: String?; var bundlePath: String? }

    private var previous: [pid_t: Prev] = [:]
    private var appCache: [pid_t: AppInfo] = [:]
    private var statics: [pid_t: Static] = [:]
    private var userNames: [uid_t: String] = [:]
    private var lastTime: UInt64 = 0
    private let timebase: (numer: UInt64, denom: UInt64)
    private let logicalCores: Int
    private let responsible: ResponsibleFn?

    public private(set) var processCount = 0
    public private(set) var totalThreads = 0
    public private(set) var totalDescriptors = 0

    public init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        timebase = (UInt64(tb.numer == 0 ? 1 : tb.numer), UInt64(tb.denom == 0 ? 1 : tb.denom))
        logicalCores = sysctlInt("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount
        if let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") {
            responsible = unsafeBitCast(sym, to: ResponsibleFn.self)
        } else {
            responsible = nil
        }
    }

    private func toNs(_ machTime: UInt64) -> UInt64 { machTime * timebase.numer / timebase.denom }

    public func sample(interval: TimeInterval) -> [ProcessSample] {
        let now = mach_absolute_time()
        let elapsed = lastTime == 0 ? interval : Double(toNs(now - lastTime)) / 1e9
        lastTime = now

        // activationPolicy consulta LaunchServices: se cachea por pid y solo se pregunta por apps nuevas.
        var appByPID: [pid_t: AppInfo] = [:]
        var appBundles: [(path: String, pid: pid_t)] = []
        var seenApps: Set<pid_t> = []
        for app in NSWorkspace.shared.runningApplications where app.processIdentifier > 0 {
            let pid = app.processIdentifier
            seenApps.insert(pid)
            let info: AppInfo
            if let cached = appCache[pid] {
                info = cached
            } else {
                info = AppInfo(isRegular: app.activationPolicy == .regular, name: app.localizedName,
                               bundleID: app.bundleIdentifier, bundlePath: app.bundleURL?.path)
                appCache[pid] = info
            }
            guard info.isRegular else { continue }
            appByPID[pid] = info
            if let p = info.bundlePath { appBundles.append((p + "/", pid)) }
        }
        appCache = appCache.filter { seenApps.contains($0.key) }

        var pids = [pid_t](repeating: 0, count: 4096)
        var n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride)))
        if n >= pids.count {
            pids = [pid_t](repeating: 0, count: n * 2)
            n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride)))
        }
        n = max(0, min(n, pids.count))

        var result: [ProcessSample] = []
        result.reserveCapacity(n)
        var newPrev: [pid_t: Prev] = [:]
        var threads = 0
        var fds = 0

        for pid in pids[0..<n] where pid > 0 {
            // PROC_PIDTBSDINFO falla en procesos de root/otros usuarios; la versión corta sí funciona.
            guard let ident = Self.identity(pid) else { continue }

            let st = staticInfo(pid: pid, ident: ident)
            var sample = ProcessSample(id: pid, parentPID: ident.ppid, name: st.name, path: st.path,
                                       user: st.user, architecture: st.arch)

            var ru = rusage_info_v4()
            let ruOK = withUnsafeMutablePointer(to: &ru) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) == 0
                }
            }
            var task = proc_taskinfo()
            let taskSize = Int32(MemoryLayout<proc_taskinfo>.size)
            let taskOK = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, taskSize) == taskSize

            if ruOK || taskOK {
                let cpuNs = ruOK ? toNs(ru.ri_user_time + ru.ri_system_time)
                                 : toNs(task.pti_total_user + task.pti_total_system)
                // Un pid reutilizado no hereda los contadores del proceso anterior.
                let prev = previous[pid].flatMap { $0.start == ident.start ? $0 : nil }
                sample.cpuPercent = processCPUPercent(previousCPUTimeNs: prev?.cpuNs, currentCPUTimeNs: cpuNs,
                                                      interval: elapsed, logicalCores: logicalCores)
                sample.memoryBytes = ruOK ? ru.ri_phys_footprint : task.pti_resident_size
                if ruOK, let prev, elapsed > 0 {
                    sample.diskReadBps = ru.ri_diskio_bytesread >= prev.diskRead
                        ? Double(ru.ri_diskio_bytesread - prev.diskRead) / elapsed : 0
                    sample.diskWriteBps = ru.ri_diskio_byteswritten >= prev.diskWrite
                        ? Double(ru.ri_diskio_byteswritten - prev.diskWrite) / elapsed : 0
                }
                newPrev[pid] = Prev(cpuNs: cpuNs, diskRead: ruOK ? ru.ri_diskio_bytesread : 0,
                                    diskWrite: ruOK ? ru.ri_diskio_byteswritten : 0, start: ident.start)
            } else {
                sample.accessible = false
            }
            if taskOK {
                sample.threads = Int(task.pti_threadnum)
                threads += sample.threads
            }
            if let count = descriptorCount(pid: pid) {
                sample.fileDescriptors = count
                fds += count
            }

            if let app = appByPID[pid] {
                sample.isApp = true
                sample.bundleID = app.bundleID
                sample.name = app.name ?? sample.name
            } else {
                sample.appPID = appOwner(pid: pid, path: st.path, ppid: ident.ppid,
                                         apps: appByPID, bundles: appBundles)
            }
            result.append(sample)
        }

        previous = newPrev
        let alive = Set(result.map(\.id))
        statics = statics.filter { alive.contains($0.key) }
        processCount = result.count
        totalThreads = threads
        totalDescriptors = fds
        return result
    }

    private func appOwner(pid: pid_t, path: String?, ppid: pid_t, apps: [pid_t: AppInfo],
                          bundles: [(path: String, pid: pid_t)]) -> pid_t? {
        if let responsible {
            let r = responsible(pid)
            if r != pid, apps[r] != nil { return r }
        }
        if apps[ppid] != nil { return ppid }
        if let path, let b = bundles.first(where: { path.hasPrefix($0.path) }) { return b.pid }
        return nil
    }

    struct Identity { var ppid: pid_t; var uid: uid_t; var name: String; var comm: String; var start: UInt64 }

    static func identity(_ pid: pid_t) -> Identity? {
        func str<T>(_ tuple: T) -> String {
            withUnsafeBytes(of: tuple) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        var bsd = proc_bsdinfo()
        let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.size)
        if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, bsdSize) == bsdSize {
            let name = str(bsd.pbi_name)
            let comm = str(bsd.pbi_comm)
            return Identity(ppid: pid_t(bsd.pbi_ppid), uid: bsd.pbi_uid, name: name.isEmpty ? comm : name,
                            comm: comm, start: bsd.pbi_start_tvsec &* 1_000_000 &+ bsd.pbi_start_tvusec)
        }
        var short = proc_bsdshortinfo()
        let shortSize = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        if proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &short, shortSize) == shortSize {
            let comm = str(short.pbsi_comm)
            return Identity(ppid: pid_t(short.pbsi_ppid), uid: short.pbsi_uid, name: comm, comm: comm, start: 0)
        }
        return nil
    }

    private func staticInfo(pid: pid_t, ident: Identity) -> Static {
        if let s = statics[pid],
           !processIdentityChanged(cachedComm: s.comm, cachedStart: s.start, comm: ident.comm, start: ident.start) {
            return s
        }
        var pathBuf = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
        let path = len > 0 ? String(cString: pathBuf) : nil
        var name = path.map { ($0 as NSString).lastPathComponent } ?? ""
        if name.isEmpty { name = ident.name }
        let s = Static(name: name.isEmpty ? "(\(pid))" : name, path: path,
                       arch: Self.isTranslated(pid) ? "Intel" : "Apple", user: userName(ident.uid),
                       comm: ident.comm, start: ident.start)
        statics[pid] = s
        return s
    }

    private func userName(_ uid: uid_t) -> String {
        if let n = userNames[uid] { return n }
        let n = getpwuid(uid).map { String(cString: $0.pointee.pw_name) } ?? "\(uid)"
        userNames[uid] = n
        return n
    }

    static func isTranslated(_ pid: pid_t) -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRANSLATED) != 0
    }
}
