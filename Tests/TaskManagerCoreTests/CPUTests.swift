import Testing
@testable import TaskManagerCore

@Test func firstSampleIsZero() {
    #expect(cpuUsage(previous: nil, current: .init(user: 10, system: 10, idle: 80, nice: 0)) == 0)
}

@Test func zeroDeltaIsZero() {
    let t = CPUTicks(user: 10, system: 10, idle: 80, nice: 0)
    #expect(cpuUsage(previous: t, current: t) == 0)
}

@Test func usage() {
    let a = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
    let b = CPUTicks(user: 30, system: 6, idle: 64, nice: 0)
    #expect(cpuUsage(previous: a, current: b) == 36)
}

@Test func staticInfoReadsThisMac() {
    let i = CPUStaticInfo.read()
    #expect(i.logicalCores > 0 && !i.brand.isEmpty)
    #expect(i.performanceCores + i.efficiencyCores == i.logicalCores || i.efficiencyCores == 0)
}

@Test func samplerReturnsOneValuePerCore() {
    let s = CPUSampler()
    _ = s.sample()
    let r = s.sample()
    #expect(r.perCore.count == CPUStaticInfo.read().logicalCores)
    #expect(r.perCore.allSatisfy { $0 >= 0 && $0 <= 100 })
}
