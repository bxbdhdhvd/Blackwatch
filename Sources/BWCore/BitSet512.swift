/// Fixed 512-bit set used as an archetype signature.
public struct BitSet512: Hashable, Sendable, Equatable {
    public var w0: UInt64 = 0
    public var w1: UInt64 = 0
    public var w2: UInt64 = 0
    public var w3: UInt64 = 0
    public var w4: UInt64 = 0
    public var w5: UInt64 = 0
    public var w6: UInt64 = 0
    public var w7: UInt64 = 0

    public static let capacity = 512

    public init() {}

    public var isEmpty: Bool {
        (w0 | w1 | w2 | w3 | w4 | w5 | w6 | w7) == 0
    }

    public mutating func insert(_ index: Int) {
        precondition(index >= 0 && index < Self.capacity, "component id out of range")
        let bit: UInt64 = 1 << (index & 63)
        switch index >> 6 {
        case 0: w0 |= bit
        case 1: w1 |= bit
        case 2: w2 |= bit
        case 3: w3 |= bit
        case 4: w4 |= bit
        case 5: w5 |= bit
        case 6: w6 |= bit
        default: w7 |= bit
        }
    }

    public mutating func remove(_ index: Int) {
        precondition(index >= 0 && index < Self.capacity, "component id out of range")
        let bit: UInt64 = ~(1 << (index & 63))
        switch index >> 6 {
        case 0: w0 &= bit
        case 1: w1 &= bit
        case 2: w2 &= bit
        case 3: w3 &= bit
        case 4: w4 &= bit
        case 5: w5 &= bit
        case 6: w6 &= bit
        default: w7 &= bit
        }
    }

    public func contains(_ index: Int) -> Bool {
        precondition(index >= 0 && index < Self.capacity, "component id out of range")
        let bit: UInt64 = 1 << (index & 63)
        switch index >> 6 {
        case 0: return (w0 & bit) != 0
        case 1: return (w1 & bit) != 0
        case 2: return (w2 & bit) != 0
        case 3: return (w3 & bit) != 0
        case 4: return (w4 & bit) != 0
        case 5: return (w5 & bit) != 0
        case 6: return (w6 & bit) != 0
        default: return (w7 & bit) != 0
        }
    }

    public func isSuperset(of other: BitSet512) -> Bool {
        (w0 & other.w0) == other.w0
            && (w1 & other.w1) == other.w1
            && (w2 & other.w2) == other.w2
            && (w3 & other.w3) == other.w3
            && (w4 & other.w4) == other.w4
            && (w5 & other.w5) == other.w5
            && (w6 & other.w6) == other.w6
            && (w7 & other.w7) == other.w7
    }

    public func isDisjoint(with other: BitSet512) -> Bool {
        (w0 & other.w0) == 0
            && (w1 & other.w1) == 0
            && (w2 & other.w2) == 0
            && (w3 & other.w3) == 0
            && (w4 & other.w4) == 0
            && (w5 & other.w5) == 0
            && (w6 & other.w6) == 0
            && (w7 & other.w7) == 0
    }

    public func union(_ other: BitSet512) -> BitSet512 {
        var result = self
        result.w0 |= other.w0
        result.w1 |= other.w1
        result.w2 |= other.w2
        result.w3 |= other.w3
        result.w4 |= other.w4
        result.w5 |= other.w5
        result.w6 |= other.w6
        result.w7 |= other.w7
        return result
    }

    public var indices: [Int] {
        var result: [Int] = []
        result.reserveCapacity(16)
        appendIndices(w0, base: 0, into: &result)
        appendIndices(w1, base: 64, into: &result)
        appendIndices(w2, base: 128, into: &result)
        appendIndices(w3, base: 192, into: &result)
        appendIndices(w4, base: 256, into: &result)
        appendIndices(w5, base: 320, into: &result)
        appendIndices(w6, base: 384, into: &result)
        appendIndices(w7, base: 448, into: &result)
        return result
    }

    private func appendIndices(_ word: UInt64, base: Int, into result: inout [Int]) {
        var bits = word
        while bits != 0 {
            let tz = bits.trailingZeroBitCount
            result.append(base + tz)
            bits &= bits &- 1
        }
    }
}
