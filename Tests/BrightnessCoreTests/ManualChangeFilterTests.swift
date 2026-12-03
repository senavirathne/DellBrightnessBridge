import BrightnessCore
import Testing

struct ManualChangeFilterTests {
    @Test func startsFromTheFirstBrightness() {
        var filter = ManualChangeFilter()
        #expect(filter.withoutManualChanges(0.4639, at: 0) == 0.4639)
    }

    // Part of an automatic fade on a MacBook Pro: a burst of notifications, some out of order.
    @Test func followsAnAutomaticFadeEvenOutOfOrder() {
        var filter = ManualChangeFilter()
        record(automaticBurst, in: &filter)
        #expect(isClose(filter.withoutManualChanges(0.8676, at: 15.72), 0.8676))
    }

    @Test func followsTheCurrentBrightnessBetweenNotifications() {
        var filter = ManualChangeFilter()
        filter.record(0.5, at: 0)
        filter.record(0.5078125, at: 1)
        #expect(filter.withoutManualChanges(0.515625, at: 1.01) == 0.515625)
    }

    @Test func holdsTheLevelWhenABrightnessKeyStepArrives() {
        var filter = ManualChangeFilter()
        filter.record(0.5, at: 0)
        filter.record(0.5625, at: 1)  // the brightness keys move in sixteenths
        #expect(filter.withoutManualChanges(0.5625, at: 1.01) == 0.5)
    }

    // A drag of the Control Center slider on a MacBook Pro, from 0% to 54%. It ends in small steps.
    @Test func holdsTheLevelThroughASliderDrag() {
        var filter = ManualChangeFilter()
        filter.record(0, at: 4.982)
        record(sliderDrag, in: &filter)
        #expect(filter.withoutManualChanges(0.5417, at: 8.3) == 0)
    }

    @Test func countsTheSmallStepsThatStartADragAsManual() {
        var filter = ManualChangeFilter()
        filter.record(0, at: 4.982)
        record(sliderDrag.prefix(3), in: &filter)
        #expect(filter.withoutManualChanges(0.1501, at: 7.98) == 0)
    }

    @Test func keepsSmallStepsFromBeforeTheLookBack() {
        var filter = ManualChangeFilter()
        filter.record(0.5, at: 0)
        filter.record(0.5078125, at: 1)
        filter.record(0.5703125, at: 1.2)
        #expect(filter.withoutManualChanges(0.5703125, at: 1.25) == 0.5078125)
    }

    @Test func followsAutomaticChangesFromTheHeldLevelAfterADrag() {
        var filter = ManualChangeFilter()
        filter.record(0, at: 4.982)
        record(sliderDrag, in: &filter)
        filter.record(0.5446, at: 9)
        #expect(isClose(filter.withoutManualChanges(0.5446, at: 9), 0.0029))
    }

    @Test func holdsUntilHalfASecondAfterTheLastBigStep() {
        var filter = ManualChangeFilter()
        filter.record(0.5, at: 0)
        filter.record(0.5625, at: 1)
        filter.record(0.5703125, at: 1.4)
        #expect(filter.withoutManualChanges(0.5703125, at: 1.45) == 0.5)
        filter.record(0.578125, at: 1.6)
        #expect(filter.withoutManualChanges(0.578125, at: 1.6) == 0.5078125)
    }

    @Test func staysWithinRangeSoTheDellRespondsWhenAutomaticChangesTurnAround() {
        var filter = ManualChangeFilter()
        filter.record(0.5, at: 0)
        filter.record(0.5625, at: 1)
        var time = 2.0
        for step in 1...36 {  // the MacBook fades to 0, pushing the held level below 0
            filter.record(0.5625 - Double(step) / 64, at: time)
            time += 0.05
        }
        for step in 1...4 {
            filter.record(Double(step) / 64, at: time)
            time += 0.05
        }
        #expect(filter.withoutManualChanges(0.0625, at: time) == 0.0625)
    }
}

private let automaticBurst: [(time: Double, value: Double)] = [
    (15.643, 0.8383), (15.643, 0.8394), (15.644, 0.8415), (15.645, 0.8436), (15.655, 0.8468),
    (15.665, 0.8489), (15.675, 0.8511), (15.675, 0.8655), (15.676, 0.8559), (15.677, 0.8602),
    (15.677, 0.8633), (15.677, 0.8532), (15.678, 0.8581), (15.711, 0.8676),
]

private let sliderDrag: [(time: Double, value: Double)] = [
    (7.920, 0.0030), (7.950, 0.0273), (7.974, 0.1501), (7.995, 0.2302), (8.003, 0.3077),
    (8.024, 0.3650), (8.044, 0.4162), (8.062, 0.4537), (8.080, 0.4795), (8.089, 0.4954),
    (8.109, 0.5039), (8.131, 0.5088), (8.139, 0.5115), (8.159, 0.5140), (8.182, 0.5180),
    (8.190, 0.5237), (8.212, 0.5290), (8.230, 0.5329), (8.239, 0.5364), (8.259, 0.5399),
    (8.276, 0.5417),
]

private func record<Notifications: Sequence>(_ notifications: Notifications, in filter: inout ManualChangeFilter)
where Notifications.Element == (time: Double, value: Double) {
    for notification in notifications {
        filter.record(notification.value, at: notification.time)
    }
}

private func isClose(_ a: Double, _ b: Double) -> Bool {
    abs(a - b) < 1e-9
}
