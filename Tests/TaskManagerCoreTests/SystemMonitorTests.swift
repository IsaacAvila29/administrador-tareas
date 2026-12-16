import Testing
@testable import TaskManagerCore

@Test func refreshIntervals() {
    #expect(RefreshSpeed.normal.interval == 1)
    #expect(RefreshSpeed.high.interval == 0.5)
    #expect(RefreshSpeed.low.interval == 4)
    #expect(RefreshSpeed.paused.interval == nil)
}

@MainActor
@Test func disappearingInterfaceFallsBackToCPU() {
    let m = SystemMonitor(testing: true)
    var s = Snapshot()
    s.networks = [NetworkSample(id: "en0", displayName: "Wi-Fi", adapterName: "Wi-Fi", kind: "Wi-Fi"),
                  NetworkSample(id: "en5", displayName: "Ethernet", adapterName: "USB", kind: "Ethernet")]
    s.disks = [DiskSample(id: "disk0", index: 0, name: "Disco 0", model: nil, capacity: 1, isSSD: true,
                          isInternal: true)]
    m.apply(s)
    #expect(m.resources.contains(.network("en5")))
    #expect(m.resolveSelection(.network("en5")) == .network("en5"))

    s.networks.removeLast()
    m.apply(s)
    #expect(!m.resources.contains(.network("en5")))
    #expect(m.networkHistories["en5"] == nil)
    #expect(m.resolveSelection(.network("en5")) == .cpu)
    #expect(m.resources == [.cpu, .memory, .disk("disk0"), .network("en0")])
}

@MainActor
@Test func gpuAppearsOnlyWhenReadable() {
    let m = SystemMonitor(testing: true)
    m.apply(Snapshot())
    #expect(!m.resources.contains(.gpu))
    var s = Snapshot(); s.gpu = 12
    m.apply(s)
    #expect(m.resources.last == .gpu && m.gpuHistory.last == 12)
}
