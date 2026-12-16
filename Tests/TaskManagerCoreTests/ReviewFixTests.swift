import Darwin
import Foundation
import Testing
@testable import TaskManagerCore

// Revisión final, Important #2: el número de descriptores debe ser real, no la pista de tamaño de xnu (+20).
@Test func descriptorCountMatchesDevFd() {
    let real = ((try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd")) ?? []).count
    let counted = descriptorCount(pid: getpid())
    #expect(counted != nil)
    #expect(abs((counted ?? 0) - real) <= 3)
}

// Important #3: un contador que se reinicia (current < previous) da tasa 0, no un pico de ~34 Gbps.
@Test func networkCounterResetIsZero() {
    let r = networkRates(previous: .init(rxBytes: 5_000_000, txBytes: 5_000_000),
                         current: .init(rxBytes: 100, txBytes: 100), interval: 1)
    #expect(r.receiveBps == 0 && r.sendBps == 0)
}

// Important #3: los contadores de 64 bits del sistema se leen para las interfaces activas.
@Test func reads64BitCounters() {
    let c = readInterfaceCounters64()
    #expect(!c.isEmpty)
    #expect(c["lo0"] != nil)
}

// Important #4: tras exec (mismo pid, otro binario) o reutilización de pid, la caché se invalida.
@Test func processIdentityChangeDetected() {
    #expect(processIdentityChanged(cachedComm: "xpcproxy", cachedStart: 10, comm: "WebContent", start: 10))
    #expect(processIdentityChanged(cachedComm: "bash", cachedStart: 10, comm: "bash", start: 99))
    #expect(!processIdentityChanged(cachedComm: "bash", cachedStart: 10, comm: "bash", start: 10))
}

// Minor #1 (subido de nivel): dos particiones no APFS del mismo disco cuentan las dos.
@Test func twoPartitionsOfSameDiskBothCount() {
    #expect(containerKey(volumeBSD: "disk4s1", firstWhole: "disk4", physical: "disk4") == "disk4s1")
    #expect(containerKey(volumeBSD: "disk3s1", firstWhole: "disk3", physical: "disk0") == "disk3")
}
