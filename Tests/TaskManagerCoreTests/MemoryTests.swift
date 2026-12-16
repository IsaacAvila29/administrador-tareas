import Testing
@testable import TaskManagerCore

@Test func memoryLikeActivityMonitor() {
    let pages = VMPages(free: 10_000, active: 200_000, inactive: 100_000, speculative: 10_000,
                        wired: 150_000, compressed: 120_000, purgeable: 5_000, external: 50_000)
    let total: UInt64 = 16 * 1024 * 1024 * 1024
    let s = makeMemoryStats(pages: pages, pageSize: 16384, total: total, swapUsed: 0, swapTotal: 0, pressureLevel: 70)
    #expect(s.used == (255_000 + 150_000 + 120_000) * 16384)
    #expect(s.cached == 55_000 * 16384)
    #expect(s.available == total - s.used)
    #expect(abs(s.usedPercent - Double(s.used) / Double(total) * 100) < 0.0001)
    #expect(s.pressurePercent == 30)
}

@Test func memoryNoUnderflowAndNilPressure() {
    let pages = VMPages(active: 10, purgeable: 50, external: 50)
    let s = makeMemoryStats(pages: pages, pageSize: 4096, total: 1 << 30, swapUsed: 0, swapTotal: 0, pressureLevel: nil)
    #expect(s.appMemory == 0)
    #expect(s.pressurePercent == nil)
}
