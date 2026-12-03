import BrightnessCore
import Testing

struct WritePlannerTests {
    @Test func writesTheFirstTargetAtOnce() {
        var planner = WritePlanner(interval: 0.25)
        #expect(planner.target(40, at: 0) == .write(40))
    }

    @Test func skipsAValueTheDellAlreadyShows() {
        var planner = WritePlanner(interval: 0.25)
        _ = planner.target(40, at: 0)
        #expect(planner.target(40, at: 1) == .skip)
    }

    @Test func writesOnlyTheLatestValueAfterTheInterval() {
        var planner = WritePlanner(interval: 0.25)
        _ = planner.target(40, at: 0)
        #expect(planner.target(41, at: 0.0625) == .retry(after: 0.1875))
        #expect(planner.target(42, at: 0.125) == .retry(after: 0.125))
        #expect(planner.next(at: 0.25) == .write(42))
    }

    @Test func dropsAChangeThatComesBackWithinTheInterval() {
        var planner = WritePlanner(interval: 0.25)
        _ = planner.target(40, at: 0)
        _ = planner.target(41, at: 0.0625)
        _ = planner.target(40, at: 0.125)
        #expect(planner.next(at: 0.25) == .skip)
    }

    @Test func writesAgainAfterInvalidate() {
        var planner = WritePlanner(interval: 0.25)
        _ = planner.target(40, at: 0)
        planner.invalidate()
        #expect(planner.target(40, at: 1) == .write(40))
    }

    @Test func retriesAFailedWriteAfterTheInterval() {
        var planner = WritePlanner(interval: 0.25)
        _ = planner.target(40, at: 0)
        planner.invalidate()
        #expect(planner.next(at: 0.125) == .retry(after: 0.125))
        #expect(planner.next(at: 0.25) == .write(40))
    }
}
