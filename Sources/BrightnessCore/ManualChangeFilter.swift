/// Tells the brightness changes you make by hand from the ones macOS's auto-brightness makes,
/// so the Dell can follow only the automatic ones.
///
/// Measured on a MacBook Pro, auto-brightness never moved more than 1.5% between two
/// notifications, even when they arrived out of order, while drags of the Control Center slider
/// moved up to 32% and then settled in small steps. So a step of at least `step` starts a manual
/// change, which lasts until `hold` seconds after its last such step. Small steps in the
/// `lookBack` seconds before it, where a drag can start, count as manual too.
public struct ManualChangeFilter {
    public let step: Double
    public let hold: Double
    public let lookBack: Double

    /// The MacBook's brightness without the manual changes. Kept within 0...1, so the Dell
    /// responds at once when automatic changes turn around.
    private var automatic: Double?
    /// The brightness in the latest notification.
    private var notified: Double?
    private var manualUntil = -Double.infinity
    /// `automatic` before each automatic step in the last `lookBack` seconds.
    private var recent: [(time: Double, automatic: Double)] = []

    public init(step: Double = 0.03, hold: Double = 0.5, lookBack: Double = 0.1) {
        self.step = step
        self.hold = hold
        self.lookBack = lookBack
    }

    /// Records the brightness that one change notification carries. The first value is the start.
    public mutating func record(_ value: Double, at time: Double) {
        guard let previous = notified, let followed = automatic else {
            start(at: value)
            return
        }
        notified = value
        recent.removeAll { time - $0.time > lookBack }
        let change = value - previous
        if abs(change) >= step {
            if let first = recent.first { automatic = first.automatic }
            recent.removeAll()
            manualUntil = time + hold
        } else if time >= manualUntil {
            recent.append((time: time, automatic: followed))
            automatic = clamped(followed + change)
        }
    }

    /// The MacBook's current brightness without the changes made by hand: the level for the Dell
    /// to follow. It stays put during a manual change. The first value is the start.
    public mutating func withoutManualChanges(_ current: Double, at time: Double) -> Double {
        guard let previous = notified, let followed = automatic else {
            start(at: current)
            return current
        }
        return time < manualUntil ? followed : clamped(followed + current - previous)
    }

    private mutating func start(at value: Double) {
        automatic = value
        notified = value
    }
}

private func clamped(_ value: Double) -> Double {
    min(max(value, 0), 1)
}
