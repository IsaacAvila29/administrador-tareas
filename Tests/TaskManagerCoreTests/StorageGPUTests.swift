import Foundation
import Testing
@testable import TaskManagerCore

@Test func storagePercentage() {
    #expect(storagePercent(used: 250, total: 1000) == 25)
    #expect(storagePercent(used: nil, total: 1000) == nil)
    #expect(storagePercent(used: 10, total: 0) == nil)
    #expect(storagePercent(used: 2000, total: 1000) == 100)
}

@Test func apfsVolumesInSameContainerCountOnce() {
    let vols = [
        VolumeSpace(physicalDisk: "disk0", container: "disk3", name: "Macintosh HD", total: 1000, available: 300),
        VolumeSpace(physicalDisk: "disk0", container: "disk3", name: "Macintosh HD - Datos", total: 1000, available: 300),
        VolumeSpace(physicalDisk: "disk4", container: "disk4", name: "USB", total: 500, available: 500),
    ]
    let s = storageByDisk(vols)
    #expect(s["disk0"]?.total == 1000 && s["disk0"]?.used == 700 && s["disk0"]?.name == "Macintosh HD")
    #expect(s["disk4"]?.used == 0)
}

@Test func availableAboveTotalDoesNotUnderflow() {
    let s = storageByDisk([VolumeSpace(physicalDisk: "disk0", container: "disk3", name: "X", total: 100, available: 150)])
    #expect(s["disk0"]?.used == 0)
}

@Test func parsesGPUStatistics() {
    let raw: [String: Any] = ["Device Utilization %": NSNumber(value: 42), "Renderer Utilization %": NSNumber(value: 40),
                              "Tiler Utilization %": NSNumber(value: 5),
                              "In use system memory": NSNumber(value: 242_991_104),
                              "Alloc system memory": NSNumber(value: 1_570_750_464)]
    let g = makeGPUStats(raw)
    #expect(g?.utilization == 42 && g?.renderer == 40 && g?.tiler == 5)
    #expect(g?.memoryInUse == 242_991_104 && g?.memoryAllocated == 1_570_750_464)
    #expect(makeGPUStats(["Renderer Utilization %": NSNumber(value: 1)]) == nil)
}

@Test func diskSamplerReportsBootDiskStorage() {
    let disks = DiskSampler().sample(interval: 1)
    let boot = disks.first { $0.isInternal }
    #expect(boot?.storageUsedPercent != nil)
    #expect((boot?.storageUsedPercent ?? -1) > 0)
}
