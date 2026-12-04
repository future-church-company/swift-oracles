/// SplitMix64: a small seedable generator that gives the same numbers on every machine, so a seed replays a history.
public struct OracleRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }

    /// Uniform in `range`.
    public mutating func nextInt(in range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &self) }

    /// True with `probability` in [0, 1].
    public mutating func nextBool(probability: Double = 0.5) -> Bool {
        Double(next() >> 11) * (1.0 / Double(UInt64(1) << 53)) < probability
    }

    /// One element of a non-empty collection.
    public mutating func element<C: Collection>(of collection: C) -> C.Element {
        collection[collection.index(collection.startIndex, offsetBy: nextInt(in: 0...(collection.count - 1)))]
    }
}
