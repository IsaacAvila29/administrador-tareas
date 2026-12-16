import Testing
@testable import TaskManagerCore

@Test func parsesLaunchctl() {
    let s = parseLaunchctlList("PID\tStatus\tLabel\n123\t0\tcom.apple.a\n-\t78\tcom.b\nbasura\n\n")
    #expect(s.count == 2)
    #expect(s[0].pid == 123 && s[0].status == "En ejecución")
    #expect(s[1].pid == nil && s[1].lastExitStatus == 78 && s[1].status == "Detenido")
    #expect(parseLaunchctlList("").isEmpty)
}

@Test func sumsUserSessions() {
    let ps = [ProcessSample.fixture(pid: 1, cpu: 2, mem: 10), ProcessSample.fixture(pid: 2, cpu: 3, mem: 5),
              ProcessSample.fixture(pid: 3, cpu: 50, mem: 1, user: "root")]
    let u = makeUserSessions(processes: ps, loggedIn: ["isaac"])
    #expect(u.count == 1 && u[0].cpuPercent == 5 && u[0].memoryBytes == 15)
}
