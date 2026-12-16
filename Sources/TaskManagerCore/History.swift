/// Historial circular de tamaño fijo. `values` siempre tiene `capacity` elementos,
/// rellenando con ceros a la izquierda (la gráfica se llena de derecha a izquierda).
public struct RingHistory: Sendable, Equatable {
    public let capacity: Int
    private var buffer: [Double]
    private var head = 0  // posición del elemento más antiguo

    public init(capacity: Int = 60) {
        self.capacity = max(1, capacity)
        self.buffer = Array(repeating: 0, count: self.capacity)
    }

    public mutating func append(_ v: Double) {
        buffer[head] = v.isFinite ? v : 0
        head = (head + 1) % capacity
    }

    public var values: [Double] {
        Array(buffer[head...] + buffer[..<head])
    }

    public var last: Double { buffer[(head - 1 + capacity) % capacity] }

    public var maxValue: Double { buffer.max() ?? 0 }
}
