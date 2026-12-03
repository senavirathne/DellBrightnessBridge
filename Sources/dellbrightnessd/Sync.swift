import BrightnessCore
import CoreGraphics
import Foundation

/// Copies the built-in display's brightness to the Dell. All work runs on one serial queue,
/// so slow DDC writes never hold up brightness notifications.
final class Sync {
    private let display: CGDirectDisplayID
    private let curve: BrightnessCurve
    private let queue = DispatchQueue(label: "com.local.dellbrightnessd.sync")
    private var planner = WritePlanner(interval: 0.25)
    private var dell: DDCChannel?
    private var retryScheduled = false
    private var failing = false

    init(display: CGDirectDisplayID, curve: BrightnessCurve) {
        self.display = display
        self.curve = curve
    }

    /// The built-in display's brightness may have changed. Safe to call from any thread.
    func builtInChanged() {
        queue.async { self.refresh() }
    }

    /// A display was added or removed: find the Dell again and rewrite its brightness.
    func displaysChanged() {
        queue.async {
            self.dell = nil
            self.planner.invalidate()
            self.refresh()
        }
    }

    // Notifications can arrive late and out of order, so the value comes from DisplayServices.
    private func refresh() {
        guard let mac = BuiltInDisplay.brightness(display) else { return }
        perform(planner.target(curve.dellBrightness(forMac: mac), at: uptime()))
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
                self.perform(self.planner.next(at: uptime()))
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
        note("Dell \(value)%")
    }
}

/// Seconds since boot, not counting sleep.
private func uptime() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
}
