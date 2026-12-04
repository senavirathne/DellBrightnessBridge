import BrightnessCore
import CoreGraphics
import Foundation

/// Copies the built-in display's brightness to the Dell. All work runs on one serial queue,
/// so slow DDC writes never hold up brightness notifications.
final class Sync {
    private let curve: BrightnessCurve
    private var filter: ManualChangeFilter?  // nil: manual changes reach the Dell too
    private var display: CGDirectDisplayID?
    private let queue = DispatchQueue(label: "com.local.dellbrightnessd.sync")
    private var planner = WritePlanner(interval: 0.25)
    private var dell: DDCChannel?
    private var retryScheduled = false
    private var failing = false

    init(curve: BrightnessCurve, filter: ManualChangeFilter?) {
        self.curve = curve
        self.filter = filter
    }

    /// Follows this built-in display from now on; nil while the lid is closed.
    func follow(_ display: CGDirectDisplayID?) {
        queue.async {
            self.display = display
            self.refresh()
        }
    }

    /// The built-in display's brightness changed to `value`, as its notification says.
    /// Safe to call from any thread.
    func builtInChanged(to value: Double?, at time: Double) {
        queue.async {
            guard let lookBack = self.filter?.lookBack else { return self.refresh() }
            if let value { self.filter?.record(value, at: time) }
            // Waits out the look-back, so the small steps that can start a manual change
            // never reach the Dell.
            self.queue.asyncAfter(deadline: .now() + lookBack) { self.refresh() }
        }
    }

    /// A display was added or removed: find the Dell again and rewrite its brightness.
    func displaysChanged() {
        queue.async {
            self.dell = nil
            self.planner.invalidate()
            self.refresh()
        }
    }

    // Notifications can arrive late and out of order, so the value to follow comes from DisplayServices.
    private func refresh() {
        guard let current = display, let brightness = BuiltInDisplay.brightness(current) else { return }
        let now = monotonicSeconds()
        let mac = filter?.withoutManualChanges(brightness, at: now) ?? brightness
        perform(planner.target(curve.dellBrightness(forMac: mac), at: now))
    }

    private func perform(_ action: WritePlanner.Action) {
        switch action {
        case .skip:
            break
        case .write(let value):
            write(value)
        case .retry(let delay):
            guard !retryScheduled else { return }
            retryScheduled = true
            queue.asyncAfter(deadline: .now() + delay) {
                self.retryScheduled = false
                self.perform(self.planner.next(at: monotonicSeconds()))
            }
        }
    }

    private func write(_ value: Int) {
        if dell == nil {
            dell = DDCChannel.firstAnswering()?.channel
        }
        guard let channel = dell, channel.writeBrightness(UInt16(value)) else {
            planner.invalidate()
            dell = nil
            if !failing { note("the Dell is not answering over DDC/CI; retrying on the next change") }
            failing = true
            return
        }
        if failing { note("the Dell is answering again") }
        failing = false
        trace("Dell \(value)%")
    }
}
