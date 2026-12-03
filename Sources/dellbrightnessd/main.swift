// dellbrightnessd: makes the Dell follow the MacBook's brightness, including auto-brightness.
//
//   dellbrightnessd [--curve mac:dell,...]
//
// The curve maps the MacBook's brightness (0 to 1) to the Dell's (0 to 100). The default,
// 0:0,1:100, keeps the same percentage. For a dimmer Dell at middle brightness, try
// --curve 0:0,0.5:20,1:100.

import AppKit
import BrightnessCore
import CoreGraphics
import Foundation

func parseCurve(_ arguments: [String]) -> BrightnessCurve {
    switch arguments.count {
    case 0:
        return .linear
    case 2 where arguments[0] == "--curve":
        if let curve = BrightnessCurve(parsing: arguments[1]) { return curve }
        fallthrough
    default:
        fail("usage: dellbrightnessd [--curve mac:dell,...], for example --curve 0:0,0.5:20,1:100")
    }
}

setvbuf(stdout, nil, _IOLBF, 0)

let curve = parseCurve(Array(CommandLine.arguments.dropFirst()))
guard let display = BuiltInDisplay.online() else { fail("no built-in display online; open the lid") }

let ddpmRunning = NSWorkspace.shared.runningApplications.contains { app in
    let name = app.localizedName ?? ""
    return name.contains("DDPM") || name.contains("Dell Display")
}
if ddpmRunning { note("DDPM is running and may change the Dell's brightness too; quit it to avoid conflicts") }

let sync = Sync(display: display, curve: curve)
guard BuiltInDisplay.observe(display, { sync.builtInChanged() }) else {
    fail("could not register for brightness notifications")
}
CGDisplayRegisterReconfigurationCallback({ _, flags, context in
    guard flags.contains(.addFlag) || flags.contains(.removeFlag), let context else { return }
    Unmanaged<Sync>.fromOpaque(context).takeUnretainedValue().displaysChanged()
}, Unmanaged.passUnretained(sync).toOpaque())

note("following the built-in display with curve \(curve)")
sync.builtInChanged()
RunLoop.main.run()
