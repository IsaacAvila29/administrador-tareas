import Testing
@testable import TaskManagerCore

@Test func averagesCPUClusterSensors() {
    let r = [SensorReading(name: "pACC MTR Temp Sensor2", celsius: 60),
             SensorReading(name: "eACC MTR Temp Sensor0", celsius: 50),
             SensorReading(name: "GPU MTR Temp Sensor1", celsius: 30),
             SensorReading(name: "PMU tdie1", celsius: 90)]
    #expect(cpuTemperature(from: r) == 55)
}

@Test func ignoresBogusReadings() {
    let r = [SensorReading(name: "pACC MTR Temp Sensor2", celsius: 58),
             SensorReading(name: "pACC MTR Temp Sensor3", celsius: -21.7),
             SensorReading(name: "pACC MTR Temp Sensor4", celsius: 200),
             SensorReading(name: "pACC MTR Temp Sensor5", celsius: .nan)]
    #expect(cpuTemperature(from: r) == 58)
}

@Test func fallsBackToPMUDie() {
    let r = [SensorReading(name: "PMU tdie1", celsius: 60),
             SensorReading(name: "PMU2 tdie3", celsius: 62),
             SensorReading(name: "PMU tdev1", celsius: -21.7),
             SensorReading(name: "gas gauge battery", celsius: 31)]
    #expect(cpuTemperature(from: r) == 61)
}

@Test func noSensorsGivesNil() {
    #expect(cpuTemperature(from: []) == nil)
    #expect(cpuTemperature(from: [SensorReading(name: "NAND CH0 temp", celsius: 47)]) == nil)
}

@Test func formatsTemperature() {
    #expect(formatTemperature(57.6) == "58 °C")
    #expect(formatTemperature(nil) == "—")
    #expect(formatTemperature(.infinity) == "—")
}

@MainActor
@Test func monitorPublishesTemperature() {
    let m = SystemMonitor(testing: true)
    var s = Snapshot(); s.cpuTemperature = 57
    m.apply(s)
    #expect(m.cpuTemperature == 57)
    m.apply(Snapshot())
    #expect(m.cpuTemperature == nil)
}

@Test func realSamplerGivesPlausibleValueOrNil() {
    if let t = TemperatureSampler().sample() { #expect(t > 1 && t < 150) }
}
