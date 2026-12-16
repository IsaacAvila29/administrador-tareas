import Testing
@testable import TaskManagerCore

@Test func diskFirstSampleZero() {
    let r = diskRates(previous: nil, current: .init(bytesRead: 10, bytesWritten: 10, readTimeNs: 1, writeTimeNs: 1),
                      interval: 1)
    #expect(r.readBps == 0 && r.writeBps == 0 && r.activePercent == 0)
}

@Test func diskActiveCapsAt100() {
    let a = DiskCounters(bytesRead: 0, bytesWritten: 0, readTimeNs: 0, writeTimeNs: 0)
    let b = DiskCounters(bytesRead: 1_000_000, bytesWritten: 0, readTimeNs: 2_000_000_000, writeTimeNs: 0)
    let r = diskRates(previous: a, current: b, interval: 1)
    #expect(r.readBps == 1_000_000 && r.activePercent == 100)
}

@Test func diskCountersGoingBackwardsAreZero() {
    let a = DiskCounters(bytesRead: 100, bytesWritten: 100, readTimeNs: 100, writeTimeNs: 100)
    let b = DiskCounters(bytesRead: 0, bytesWritten: 0, readTimeNs: 0, writeTimeNs: 0)
    let r = diskRates(previous: a, current: b, interval: 1)
    #expect(r.readBps == 0 && r.writeBps == 0 && r.activePercent == 0)
}

@Test func networkCounterWraps() {
    #expect(counterDelta(previous: UInt32.max - 9, current: 10) == 20)  // utilidad de 32 bits que se conserva
    #expect(counterDelta(previous: 100, current: 150) == 50)
}

@Test func networkRatesInBits() {
    let r = networkRates(previous: .init(rxBytes: 0, txBytes: 0), current: .init(rxBytes: 1000, txBytes: 500),
                         interval: 2)
    #expect(r.receiveBps == 4000 && r.sendBps == 2000)
    #expect(networkRates(previous: nil, current: .init(rxBytes: 9, txBytes: 9), interval: 1) == (0, 0))
}
