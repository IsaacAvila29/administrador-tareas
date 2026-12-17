import Darwin
import Foundation

public struct SensorReading: Sendable, Equatable {
    public var name: String
    public var celsius: Double
    public init(name: String, celsius: Double) { self.name = name; self.celsius = celsius }
}

/// Temperatura del CPU a partir de los sensores térmicos: promedio de los clusters de núcleos (pACC/eACC);
/// si no existen, de los sensores de die del PMU ("tdie"). Descarta lecturas fuera de 1…150 °C.
public func cpuTemperature(from readings: [SensorReading]) -> Double? {
    let valid = readings.filter { $0.celsius.isFinite && $0.celsius >= 1 && $0.celsius <= 150 }
    func average(_ match: (String) -> Bool) -> Double? {
        let v = valid.filter { match($0.name) }.map(\.celsius)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
    return average { $0.hasPrefix("pACC") || $0.hasPrefix("eACC") }
        ?? average { $0.hasPrefix("PMU") && $0.contains("tdie") }
}

/// Lee los sensores térmicos de Apple Silicon a través de IOHIDEventSystemClient (API privada, sin root).
/// Los símbolos se resuelven con dlsym: si faltan en alguna versión de macOS, `sample()` devuelve nil.
public final class TemperatureSampler: @unchecked Sendable {
    private typealias CreateFn = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias SetMatchingFn = @convention(c) (AnyObject, CFDictionary) -> Int32
    private typealias CopyServicesFn = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
    private typealias CopyPropertyFn = @convention(c) (AnyObject, CFString) -> Unmanaged<AnyObject>?
    private typealias CopyEventFn = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias FloatValueFn = @convention(c) (AnyObject, Int32) -> Double

    private static let temperatureEvent: Int64 = 15            // kIOHIDEventTypeTemperature
    private static let temperatureField: Int32 = 15 << 16      // IOHIDEventFieldBase(kIOHIDEventTypeTemperature)

    private let copyServices: CopyServicesFn?
    private let copyProperty: CopyPropertyFn?
    private let copyEvent: CopyEventFn?
    private let floatValue: FloatValueFn?
    private let client: AnyObject?

    public init() {
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil } // RTLD_DEFAULT
            return unsafeBitCast(p, to: T.self)
        }
        let create = sym("IOHIDEventSystemClientCreate", CreateFn.self)
        let setMatching = sym("IOHIDEventSystemClientSetMatching", SetMatchingFn.self)
        copyServices = sym("IOHIDEventSystemClientCopyServices", CopyServicesFn.self)
        copyProperty = sym("IOHIDServiceClientCopyProperty", CopyPropertyFn.self)
        copyEvent = sym("IOHIDServiceClientCopyEvent", CopyEventFn.self)
        floatValue = sym("IOHIDEventGetFloatValue", FloatValueFn.self)

        guard let create, let setMatching, let c = create(kCFAllocatorDefault)?.takeRetainedValue() else {
            client = nil
            return
        }
        // Página de uso del fabricante Apple (0xff00), uso 5: sensores de temperatura.
        _ = setMatching(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        client = c
    }

    /// Temperatura del CPU en °C, o nil si no se puede leer.
    public func sample() -> Double? { cpuTemperature(from: readings()) }

    func readings() -> [SensorReading] {
        guard let client, let copyServices, let copyProperty, let copyEvent, let floatValue,
              let services = copyServices(client)?.takeRetainedValue() as [AnyObject]? else { return [] }
        var result: [SensorReading] = []
        for service in services {
            guard let name = copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String,
                  let event = copyEvent(service, Self.temperatureEvent, 0, 0)?.takeRetainedValue() else { continue }
            result.append(SensorReading(name: name, celsius: floatValue(event, Self.temperatureField)))
        }
        return result
    }
}
