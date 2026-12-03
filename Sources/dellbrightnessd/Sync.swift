import BrightnessCore
import CoreGraphics
import Foundation

/// Copies the built-in display's brightness to the Dell. All work runs on one serial queue,
/// so slow DDC writes never hold up brightness notifications.
final class Sync {
    private let curve: BrightnessCurve
    private var display: CGDirectDisplayID?
    private let queue = DispatchQueue(label: "com.local.dellbrightnessd.sync")
    private var planner = WritePlanner(interval: 0.25)
    private var dell: DDCChannel?
    private var retryScheduled = false
    private var failing = false

    init(curve: BrightnessCurve) {
        self.curve = curve
    }

    /// Follows this built-in display from now on; nil while the lid is closed.
    func follow(_ display: CGDirectDisplayID?) {
        queue.async {
            self.display = display
            self.refresh()
        }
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
        guard let current = display, let mac = BuiltInDisplay.brightness(current) else { return }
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
        trace("Dell \(value)%")
    }
}

/// Seconds since boot, not counting sleep.
private func uptime() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
}
