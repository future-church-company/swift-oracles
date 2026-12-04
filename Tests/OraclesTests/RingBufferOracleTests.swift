import Oracles
import Testing

// The worked example (README "A worked example"): a fixed-capacity ring buffer that keeps the newest items, checked
// against a plain array.

/// The code under test: storage, a head index and a count, with the wrap-around arithmetic where bugs hide.
struct RingBuffer<Element> {
    private var storage: [Element?]
    private var head = 0
    private(set) var count = 0
    var capacity: Int { storage.count }

    init(capacity: Int) { storage = Array(repeating: nil, count: capacity) }

    /// Appends `element`; when full, the oldest item goes. Returns the item that went, if any.
    mutating func push(_ element: Element) -> Element? {
        let tail = (head + count) % capacity
        if count == capacity {
            let evicted = storage[head]
            storage[head] = element
            head = (head + 1) % capacity
            return evicted
        }
        storage[tail] = element
        count += 1
        return nil
    }

    /// Removes and returns the oldest item.
    mutating func pop() -> Element? {
        guard count > 0 else { return nil }
        defer {
            storage[head] = nil
            head = (head + 1) % capacity
            count -= 1
        }
        return storage[head]
    }

    var elements: [Element] { (0..<count).compactMap { storage[(head + $0) % capacity] } }
}

enum RingBufferOracle: Oracle {
    static let capacity = 4

    enum Step: Sendable, CustomStringConvertible {
        case push(Int)
        case pop
        var description: String { if case .push(let n) = self { "push(\(n))" } else { "pop" } }
    }

    /// What one step returned, and every item the buffer holds afterwards, oldest first.
    struct Observation: Equatable, CustomStringConvertible {
        var returned: Int?
        var items: [Int]
        var description: String { "returned \(returned.map(String.init) ?? "nil"), items \(items)" }
    }

    static let laws = [
        Law(
            "newest kept",
            statement: "a push appends; when the buffer is full, the oldest item goes and is returned; a pop returns the oldest",
            authority: "RingBuffer's doc comments",
            limits: "one buffer, capacity 4; no concurrency"),
        Law(
            "capacity",
            statement: "the buffer never holds more than its capacity",
            authority: "RingBuffer.init(capacity:)",
            limits: "judged on the observation alone"),
    ]

    static let reach = ["evicted": 100, "pop": 100, "empty pop": 50]

    static func history(_ random: inout OracleRandom) -> [Step] {
        (0..<random.nextInt(in: 1...30)).map { tag in random.nextBool(probability: 0.6) ? .push(tag) : .pop }
    }

    static func start() -> (model: [Int], real: RingBuffer<Int>) { ([], RingBuffer(capacity: capacity)) }

    static func expect(_ items: inout [Int], _ step: Step) -> Observation {
        switch step {
        case .push(let n):
            items.append(n)
            let evicted = items.count > capacity ? items.removeFirst() : nil
            return Observation(returned: evicted, items: items)
        case .pop:
            return Observation(returned: items.isEmpty ? nil : items.removeFirst(), items: items)
        }
    }

    static func drive(_ buffer: inout RingBuffer<Int>, _ step: Step) -> Observation {
        let returned: Int? = if case .push(let n) = step { buffer.push(n) } else { buffer.pop() }
        return Observation(returned: returned, items: buffer.elements)
    }

    static func check(_ step: Step, actual: Observation, expected: Observation) throws(OracleViolation) {
        try holds(laws[1], "after \(step)", actual.items.count <= capacity, "\(actual.items.count) items")
        try differs(laws[0], "after \(step)", actual: actual, expected: expected)
    }

    static func reached(_ step: Step, _ expected: Observation) -> [String] {
        switch step {
        case .push: expected.returned == nil ? [] : ["evicted"]
        case .pop: expected.returned == nil ? ["empty pop"] : ["pop"]
        }
    }
}

@Suite("Worked example: a ring buffer")
struct RingBufferOracleTests {
    @Test func campaign() async { await RingBufferOracle.campaign(runs: 2_000) }

    /// A planted bug in the code: a buffer that forgets to evict, one item too many.
    @Test func calibrationNoEviction() async {
        await RingBufferOracle.calibrate("no eviction", law: "capacity") { step, observation in
            if case .push = step, let evicted = observation.returned { observation.items.insert(evicted, at: 0) }
        }
    }

    /// A planted bug in the wiring: pop returns the newest item instead of the oldest.
    @Test func calibrationPopNewest() async {
        await RingBufferOracle.calibrate("pop takes the newest", law: "newest kept", mutant: { buffer, step in
            guard case .pop = step, let newest = buffer.elements.last, buffer.count > 1 else {
                return RingBufferOracle.drive(&buffer, step)
            }
            var rest = buffer.elements.dropLast().makeIterator()
            buffer = RingBuffer(capacity: RingBufferOracle.capacity)
            while let item = rest.next() { _ = buffer.push(item) }
            return RingBufferOracle.Observation(returned: newest, items: buffer.elements)
        })
    }

    /// A shrunk history kept as a regression: a pop after the buffer wrapped twice.
    @Test func regressionWrappedTwice() async {
        await RingBufferOracle.regression("wrapped twice", (0..<9).map { .push($0) } + [.pop, .pop])
    }
}
