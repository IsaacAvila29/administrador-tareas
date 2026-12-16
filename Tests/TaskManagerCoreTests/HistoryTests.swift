import Testing
@testable import TaskManagerCore

@Test func ringFillsFromRight() {
    var h = RingHistory(capacity: 3)
    h.append(5)
    #expect(h.values == [0, 0, 5])
    h.append(6); h.append(7); h.append(8)
    #expect(h.values == [6, 7, 8])
    #expect(h.last == 8)
}

@Test func ringRejectsNaN() {
    var h = RingHistory(capacity: 2)
    h.append(.nan)
    #expect(h.values == [0, 0])
}
