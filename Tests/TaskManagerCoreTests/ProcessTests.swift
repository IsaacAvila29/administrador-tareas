import Darwin
import Testing
@testable import TaskManagerCore

extension ProcessSample {
    static func fixture(pid: pid_t, isApp: Bool = false, appPID: pid_t? = nil, cpu: Double = 0,
                        mem: UInt64 = 0, user: String = "isaac") -> ProcessSample {
        ProcessSample(id: pid, name: "p\(pid)", user: user, cpuPercent: cpu, memoryBytes: mem,
                      isApp: isApp, appPID: appPID)
    }
}

private func failure(_ r: Result<Void, TerminateError>) -> TerminateError? {
    if case .failure(let e) = r { return e }
    return nil
}

@Test func processCPUWholeMachine() {
    #expect(processCPUPercent(previousCPUTimeNs: 0, currentCPUTimeNs: 2_000_000_000, interval: 1,
                              logicalCores: 8) == 25)
    #expect(processCPUPercent(previousCPUTimeNs: nil, currentCPUTimeNs: 5, interval: 1, logicalCores: 8) == 0)
    #expect(processCPUPercent(previousCPUTimeNs: 10, currentCPUTimeNs: 5, interval: 1, logicalCores: 8) == 0)
}

@Test func groupsHelpersUnderApp() {
    let app = ProcessSample.fixture(pid: 10, isApp: true, cpu: 5, mem: 100)
    let helper = ProcessSample.fixture(pid: 11, appPID: 10, cpu: 3, mem: 50)
    let daemon = ProcessSample.fixture(pid: 20, cpu: 1, mem: 10)
    let g = groupProcesses([app, helper, daemon])
    #expect(g.apps.count == 1 && g.apps[0].children.map(\.id) == [11])
    #expect(g.apps[0].cpuPercent == 8 && g.apps[0].memoryBytes == 150)
    #expect(g.background.map(\.id) == [20])
}

@Test func helperOfMissingAppGoesToBackground() {
    let orphan = ProcessSample.fixture(pid: 11, appPID: 99)
    #expect(groupProcesses([orphan]).background.map(\.id) == [11])
}

@Test func terminateUnknownPID() {
    #expect(failure(terminate(pid: 999_999, force: false)) == .notFound)
}

@Test func terminateRootProcessDenied() {
    #expect(failure(terminate(pid: 1, force: false)) == .accessDenied)
}

@Test func samplerSurvivesAndSeesSelf() {
    let s = ProcessSampler()
    _ = s.sample(interval: 1)
    let all = s.sample(interval: 1)
    let me = all.first { $0.id == getpid() }
    #expect(me != nil)
    #expect(me?.accessible == true && (me?.memoryBytes ?? 0) > 0)
    #expect(all.contains { $0.id == 1 })  // launchd aparece aunque no sea accesible
    #expect(s.processCount == all.count && s.totalThreads > 0)
}
