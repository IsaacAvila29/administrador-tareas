import Foundation
import SystemConfiguration

public struct ServiceEntry: Sendable, Identifiable, Equatable {
    public var id: String
    public var pid: Int?
    public var lastExitStatus: Int?
    public var status: String { pid != nil ? "En ejecución" : "Detenido" }
}

/// Formato de `launchctl list`: "PID\tStatus\tLabel" con encabezado.
public func parseLaunchctlList(_ output: String) -> [ServiceEntry] {
    output.split(separator: "\n").dropFirst().compactMap { line in
        let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard cols.count >= 3 else { return nil }
        let label = cols[2...].joined(separator: "\t").trimmingCharacters(in: .whitespaces)
        guard !label.isEmpty else { return nil }
        return ServiceEntry(id: label, pid: Int(cols[0]), lastExitStatus: Int(cols[1]))
    }
}

/// Ejecuta un comando con timeout; devuelve stdout o nil.
func runCommand(_ path: String, _ args: [String], timeout: TimeInterval = 3) -> String? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return nil }
    let deadline = Date().addingTimeInterval(timeout)
    var data = Data()
    let handle = out.fileHandleForReading
    let group = DispatchGroup()
    group.enter()
    DispatchQueue.global().async {
        data = handle.readDataToEndOfFile()
        group.leave()
    }
    if group.wait(timeout: .now() + max(0, deadline.timeIntervalSinceNow)) == .timedOut {
        p.terminate()
        return nil
    }
    p.waitUntilExit()
    return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
}

public func readServices() -> [ServiceEntry] {
    parseLaunchctlList(runCommand("/bin/launchctl", ["list"]) ?? "")
        .sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
}

public struct StartupItem: Sendable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var kind: String
    public var enabled: Bool?
    public var path: String?
}

public func readStartupItems() -> [StartupItem] {
    var items: [StartupItem] = []
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let dirs: [(String, String)] = [
        ("\(home)/Library/LaunchAgents", "Agente de usuario"),
        ("/Library/LaunchAgents", "Agente del sistema"),
        ("/Library/LaunchDaemons", "Demonio"),
    ]
    for (dir, kind) in dirs {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        for f in files where f.hasSuffix(".plist") {
            let full = "\(dir)/\(f)"
            guard let dict = NSDictionary(contentsOfFile: full) as? [String: Any] else { continue }
            let label = dict["Label"] as? String ?? (f as NSString).deletingPathExtension
            let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first
            let disabled = dict["Disabled"] as? Bool
            items.append(StartupItem(id: full, name: label, kind: kind,
                                     enabled: disabled.map { !$0 } ?? true, path: program ?? full))
        }
    }
    if let out = runCommand("/usr/bin/osascript",
                            ["-e", "tell application \"System Events\" to get the name of every login item"]) {
        for name in out.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        where !name.isEmpty {
            items.append(StartupItem(id: "login:\(name)", name: name, kind: "Ítem de inicio de sesión",
                                     enabled: true, path: nil))
        }
    }
    return items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
}

public struct UserSession: Sendable, Identifiable, Equatable {
    public var id: String
    public var fullName: String
    public var cpuPercent: Double
    public var memoryBytes: UInt64
}

public func makeUserSessions(processes: [ProcessSample], loggedIn: [String]) -> [UserSession] {
    loggedIn.map { user in
        let mine = processes.filter { $0.user == user }
        let full = NSFullUserName()
        return UserSession(id: user, fullName: user == NSUserName() ? full : user,
                           cpuPercent: min(100, mine.reduce(0) { $0 + $1.cpuPercent }),
                           memoryBytes: mine.reduce(0) { $0 + $1.memoryBytes })
    }
}

public func loggedInUsers() -> [String] {
    var names = Set<String>()
    if let console = SCDynamicStoreCopyConsoleUser(nil, nil, nil) as String?, console != "loginwindow" {
        names.insert(console)
    }
    if let out = runCommand("/usr/bin/who", []) {
        for line in out.split(separator: "\n") {
            if let n = line.split(separator: " ").first { names.insert(String(n)) }
        }
    }
    if names.isEmpty { names.insert(NSUserName()) }
    return names.sorted()
}
