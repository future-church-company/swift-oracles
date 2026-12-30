# swift-oracles

Oracle testing for Swift. State a law, model it independently, generate histories, and check the code under test
against the model after every step.

Based on [TanStack Oracles](https://tanstack.com/oracles). A Swift port that tracks its concepts and releases. Not
affiliated with TanStack.

- **Laws, not examples.** Each law is a record with a statement, the authority behind it, and its limits. A failure
  prints all three, so a reader can tell a bug in the code from a mistake in the model.
- **Honest by construction.** Reach checks that a campaign actually entered the hard cases. Calibrations plant wrong
  answers that the named law must reject, which proves the check can fail.
- **Small and replayable.** A failing history is shrunk to its smallest form that still breaks the same law, and is
  printed with a one-line command that reruns exactly that history.

Swift Testing first, with an optional XCTest bridge. SwiftPM only, no dependencies. `CC0-1.0 OR MIT-0` ([LICENSE](LICENSE)).

## Install

```swift
.package(url: "https://github.com/future-church-company/swift-oracles", from: "0.0.0"),
// in your test target:
.product(name: "Oracles", package: "swift-oracles"),
```

## A worked example

The code under test is a ring buffer: fixed capacity, keeps the newest items, with wrap-around arithmetic where bugs
like to hide. The model is a plain array.

```swift
import Oracles
import Testing

enum RingBufferOracle: Oracle {
    enum Step: Sendable { case push(Int), pop }
    struct Observation: Equatable { var returned: Int?; var items: [Int] }

    static let laws = [
        Law("newest kept",
            statement: "a push appends; when full, the oldest item goes and is returned; a pop returns the oldest",
            authority: "RingBuffer's doc comments",
            limits: "one buffer, capacity 4; no concurrency"),
        Law("capacity",
            statement: "the buffer never holds more than its capacity",
            authority: "RingBuffer.init(capacity:)",
            limits: "judged on the observation alone"),
    ]
    // Every campaign must enter these states this many times.
    static let reach = ["evicted": 100, "wrapped pop": 100, "empty pop": 50]

    // The history grammar.
    static func history(_ random: inout OracleRandom) -> [Step] {
        (0..<random.nextInt(in: 1...30)).map { n in random.nextBool(probability: 0.6) ? .push(n) : .pop }
    }

    static func start() -> (model: [Int], real: RingBuffer<Int>) { ([], RingBuffer(capacity: 4)) }

    // The model: never calls the code under test.
    static func expect(_ items: inout [Int], _ step: Step) -> Observation {
        switch step {
        case .push(let n):
            items.append(n)
            return Observation(returned: items.count > 4 ? items.removeFirst() : nil, items: items)
        case .pop:
            return Observation(returned: items.isEmpty ? nil : items.removeFirst(), items: items)
        }
    }

    // The driver: runs the real code and observes it, as plain data.
    static func drive(_ buffer: inout RingBuffer<Int>, _ step: Step) -> Observation {
        let returned: Int? = if case .push(let n) = step { buffer.push(n) } else { buffer.pop() }
        return Observation(returned: returned, items: buffer.elements)
    }

    // The only place a law fails. Structural laws first, then the model.
    static func check(_ step: Step, actual: Observation, expected: Observation) throws(OracleViolation) {
        try holds(laws[1], "after \(step)", actual.items.count <= 4, "\(actual.items.count) items")
        try differs(laws[0], "after \(step)", actual: actual, expected: expected)
    }

    static func reached(_ step: Step, _ expected: Observation) -> [String] { /* … */ }
}

@Suite struct RingBufferOracleTests {
    @Test func campaign() async { await RingBufferOracle.campaign(runs: 2_000) }

    // A planted bug that the "capacity" law, and no other, must reject.
    @Test func calibrationNoEviction() async {
        await RingBufferOracle.calibrate("no eviction", law: "capacity") { step, observation in
            if case .push = step, let evicted = observation.returned { observation.items.insert(evicted, at: 0) }
        }
    }
}
```

The full file is [Tests/OraclesTests/RingBufferOracleTests.swift](Tests/OraclesTests/RingBufferOracleTests.swift).
When a law breaks, the issue reads like this. This is the real output of the self-test's planted bug, a counter
that wraps at 3:

```
CounterOracle broke "counts" at after increment: 
  actual   0
  expected 3 (step 2, seed 2, shrunk from 7 to 3 steps)
law "counts": the count is the number of increments
  authority: this test
  limits: none
  history: ["increment", "increment", "increment"]
  replay: ORACLE_REPLAY='CounterOracle@2:2,4,6'
  run: ORACLE_REPLAY='CounterOracle@2:2,4,6' swift test --filter 'campaign()'
```

## The pieces

| Piece | What it is |
|---|---|
| `Law` | A promise with its `statement`, `authority` and `limits`. `laws[0]` is the model's law. |
| `history(_:)` | The grammar: a seeded list of steps. A step names its target by position, so a shrunk history still makes sense. |
| `expect(_:_:)` | The model. It computes the whole expected observation from its own plain state. |
| `drive(_:_:)` | Runs the step through the code under test and returns what it shows, as plain data. It may be `async`. |
| `check` | Defaults to `differs(laws[0], …)`. Add structural laws with `holds` and contract choices with `oneOf`. |
| `reach`, `measured`, `reached` | The states a history entered. Required states have per-campaign minimums; a state in neither list fails. |
| `calibrate` | A planted wrong answer: `corrupt` bends an observation, `mutant` wires the code wrongly. Exactly the named law must reject it. With no `history`, the generated campaign has to find the kill itself. |
| `regression` | A named history that must pass, kept from a shrunk failure. |

Environment: `ORACLE_SEED` moves the seed base, `ORACLE_RUNS` multiplies every campaign's runs, and `ORACLE_REPLAY`
reruns one reported history. Every campaign also runs a few histories twice and compares their traces.

**XCTest:** `import OraclesXCTest`, then `XCTAssertOracle(await RingBufferOracle.runCampaign())`. The `run…` functions
return an `OracleReport`, so any harness can judge them.

[docs/Concepts.md](docs/Concepts.md) explains the method in more depth.

## Parity with TanStack Oracles

Tracks TanStack Oracles 0.0 (synced to 0.0.1). Our MAJOR.MINOR follows theirs, and our PATCH counts on its own
([docs/Releases.md](docs/Releases.md)). Nothing watches for upstream releases: a port starts
when somebody opens a "Port TanStack Oracles vX.Y.Z" issue, and this table changes with it.

Run `./test.sh` before you merge.

| Concept | Status |
|---|---|
| Law records (statement, authority, limits) | Done |
| Seeded generated histories, run multiplier, seed override | Done |
| Independent model compared after every step | Done |
| Allowed sets (`oneOf`) | Done |
| Forward cut ("may skip states, never go back") | Not yet |
| Reach: required, measured, undeclared states fail | Done |
| Constructed histories (built to enter named states) | Not yet |
| Fixed histories (named regressions) | Done |
| Calibrations: corrupted observation, mutant driver | Done |
| Shrinking that keeps the first failure's law | Done (delta debugging over steps, not integrated shrinking) |
| Replayable failures | Done (seed plus kept steps, one line) |
| Determinism check | Done |
| A random campaign on every run | Not yet (fixed seeds by default; `ORACLE_SEED` explores) |
| Schedules as data | By convention: a step names which pending work settles |
| Bounded turns and a virtual clock | Not yet |
| Probes bound to states, with predictions | Not yet |
| Gap check (mutation testing of owned code) | Not yet |
| Work bound | Not yet |
| Lint rules | Not yet |

## Acknowledgements

The method, its vocabulary and its discipline come from [TanStack Oracles](https://github.com/TanStack/oracles) by
Kyle Mathews and contributors (MIT). This package copies none of its code or docs; it is a separate Swift
implementation of the same ideas.

## Licence

`CC0-1.0 OR MIT-0`, at your option ([LICENSE](LICENSE)): public domain where the law allows, and MIT No Attribution
where a permissive licence is needed instead. Neither asks for attribution.
