import CoreGraphics
import Foundation

/// The MacBook's own display, read through the private DisplayServices framework.
enum BuiltInDisplay {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Register = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, CGDirectDisplayID) -> Int32

    private static let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let getBrightness = requiredSymbol(path, "DisplayServicesGetBrightness", as: GetBrightness.self)
    private static let register = requiredSymbol(path, "DisplayServicesRegisterForBrightnessChangeNotifications", as: Register.self)
    private static let unregister = requiredSymbol(path, "DisplayServicesUnregisterForBrightnessChangeNotifications", as: Unregister.self)

    // Set before registering; DisplayServices calls it on its own thread.
    private static var onChange: ((Double?) -> Void)?

    static func online() -> CGDirectDisplayID? {
        onlineDisplays().first { CGDisplayIsBuiltin($0) != 0 }
    }

    /// 0...1, or nil when DisplayServices can't read it.
    static func brightness(_ display: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        return getBrightness(display, &value) == 0 ? Double(value) : nil
    }

    /// Calls `handler` on every brightness change, including each step of a fade, with the
    /// brightness the notification carries.
    static func observe(_ display: CGDirectDisplayID, _ handler: @escaping (Double?) -> Void) -> Bool {
        onChange = handler
        return register(display, display, { _, _, _, _, userInfo in
            BuiltInDisplay.onChange?((userInfo as NSDictionary?)?["value"] as? Double)
        }) == 0
    }

    static func stopObserving(_ display: CGDirectDisplayID) {
        _ = unregister(display, display)
    }
}
