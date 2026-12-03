import BrightnessCore
import CoreGraphics
import Foundation

/// Keeps dellbrightnessd attached to the built-in display as it comes and goes with the lid,
/// and passes display changes on to Sync. Runs on the main thread.
final class Service {
    private let curve: BrightnessCurve
    private let sync: Sync
    private var followed: CGDirectDisplayID?

    init(curve: BrightnessCurve) {
        self.curve = curve
        self.sync = Sync(curve: curve)
    }

    func start() {
        CGDisplayRegisterReconfigurationCallback({ _, flags, context in
            guard flags.contains(.addFlag) || flags.contains(.removeFlag), let context else { return }
            let service = Unmanaged<Service>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { service.displaysChanged() }
        }, Unmanaged.passUnretained(self).toOpaque())
        followBuiltInDisplay()
    }

    private func displaysChanged() {
        followBuiltInDisplay()
        sync.displaysChanged()
    }

    private func followBuiltInDisplay() {
        let current = BuiltInDisplay.online()
        guard current != followed else { return }
        if let previous = followed { BuiltInDisplay.stopObserving(previous) }
        followed = current
        sync.follow(current)
        guard let display = current else {
            note("waiting for the built-in display")
            return
        }
        let sync = self.sync
        guard BuiltInDisplay.observe(display, { sync.builtInChanged() }) else {
            fail("could not register for brightness notifications")
        }
        note("following the built-in display with curve \(curve)")
    }
}
