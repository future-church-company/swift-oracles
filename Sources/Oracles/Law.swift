/// A promise a reader could check without reading the code under test.
public struct Law: Sendable, CustomStringConvertible {
    public let name: String
    public let statement: String
    /// Where the promise comes from: a spec and its section, or a dated decision and who made it. The code's own output
    /// is evidence, never authority.
    public let authority: String
    /// What the law does not establish.
    public let limits: String

    public init(_ name: String, statement: String, authority: String, limits: String) {
        (self.name, self.statement, self.authority, self.limits) = (name, statement, authority, limits)
    }

    public var description: String { "law \"\(name)\": \(statement)\n  authority: \(authority)\n  limits: \(limits)" }
}

/// The only way a law fails. Thrown by `check`, usually through `differs`, `holds` or `oneOf`.
public struct OracleViolation: Error, CustomStringConvertible, Sendable {
    public let law: String
    public let checkpoint: String
    public let detail: String

    public init(law: String, checkpoint: String, detail: String) {
        (self.law, self.checkpoint, self.detail) = (law, checkpoint, detail)
    }

    public var description: String { "\"\(law)\" at \(checkpoint): \(detail)" }
}

/// Fails `law` when the observed value isn't the model's.
public func differs<T: Equatable>(
    _ law: Law, _ checkpoint: @autoclosure () -> String, actual: T, expected: T
) throws(OracleViolation) {
    guard actual != expected else { return }
    throw OracleViolation(law: law.name, checkpoint: checkpoint(), detail: "\n  actual   \(actual)\n  expected \(expected)")
}

/// Fails `law` when the observed value is none of the answers the contract allows (an order it leaves open, say).
public func oneOf<T: Equatable>(
    _ law: Law, _ checkpoint: @autoclosure () -> String, actual: T, allowed: [T]
) throws(OracleViolation) {
    guard !allowed.contains(actual) else { return }
    throw OracleViolation(law: law.name, checkpoint: checkpoint(), detail: "\n  actual  \(actual)\n  allowed \(allowed)")
}

/// Fails `law` when `ok` is false: a structural promise judged on the observation alone.
public func holds(
    _ law: Law, _ checkpoint: @autoclosure () -> String, _ ok: Bool, _ detail: @autoclosure () -> String
) throws(OracleViolation) {
    if !ok { throw OracleViolation(law: law.name, checkpoint: checkpoint(), detail: detail()) }
}

/// A violation at step `step` (0-based) of a history.
public struct OracleFailure: Error, CustomStringConvertible, Sendable {
    public let step: Int
    public let violation: OracleViolation
    public var description: String { "step \(step): \(violation)" }
}
