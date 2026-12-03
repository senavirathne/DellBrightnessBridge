/// Decides when to write the Dell's brightness: never a value it already shows,
/// at most once per interval, and always the latest value once changes stop.
public struct WritePlanner {
    public enum Action: Equatable {
        case skip
        case write(Int)
        /// Call `next(at:)` after this many seconds.
        case retry(after: Double)
    }

    public let interval: Double
    private var latest: Int?
    private var written: Int?
    private var writtenAt: Double?

    public init(interval: Double) {
        self.interval = interval
    }

    /// Records a new target brightness and says what to do now. Times are in seconds.
    public mutating func target(_ value: Int, at now: Double) -> Action {
        latest = value
        return next(at: now)
    }

    /// Says what to do now for the latest target.
    public mutating func next(at now: Double) -> Action {
        guard let target = latest, target != written else { return .skip }
        if let last = writtenAt, now - last < interval {
            return .retry(after: interval - (now - last))
        }
        written = target
        writtenAt = now
        return .write(target)
    }

    /// Forgets what the Dell shows, so the next target is written even if unchanged.
    public mutating func invalidate() {
        written = nil
    }
}
