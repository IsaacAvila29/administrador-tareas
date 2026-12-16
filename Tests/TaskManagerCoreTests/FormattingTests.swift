import Testing
@testable import TaskManagerCore

@Test func bytes() {
    #expect(formatBytes(0) == "0 B")
    #expect(formatBytes(220_200_960) == "210 MB")
    #expect(formatBytes(1_288_490_189) == "1.2 GB")
}

@Test func bitRate() {
    #expect(formatBitRate(0) == "0 Kbps")
    #expect(formatBitRate(56_000) == "56.0 Kbps")
    #expect(formatBitRate(216_000) == "216 Kbps")
    #expect(formatBitRate(1_500_000) == "1.5 Mbps")
    #expect(formatBitRate(-5) == "0 Kbps")
}

@Test func uptime() {
    #expect(formatUptime(1 * 86400 + 22 * 3600 + 46 * 60 + 45) == "1:22:46:45")
    #expect(formatUptime(3723) == "0:01:02:03")
}

@Test func niceScale() {
    #expect(niceCeiling(0) == 1)
    #expect(niceCeiling(.nan) == 1)
    #expect(niceCeiling(130) == 200)
    #expect(niceCeiling(4_200) == 5_000)
    #expect(niceCeiling(9_000_000) == 10_000_000)
    #expect(niceCeiling(1000) == 1000)
}
