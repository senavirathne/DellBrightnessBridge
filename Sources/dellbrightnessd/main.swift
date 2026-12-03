// dellbrightnessd: makes the Dell follow the MacBook's brightness, including auto-brightness.
//
//   dellbrightnessd [--curve mac:dell,...] [--check]
//
// The curve maps the MacBook's brightness (0 to 1) to the Dell's (0 to 100). The default,
// 0:0,1:100, keeps the same percentage. For a dimmer Dell at middle brightness, try
// --curve 0:0,0.5:20,1:100. --check prints the curve and exits, so install.sh can
// validate options before handing them to launchd.
//
// It is event-driven: between brightness and display events it sleeps in the run loop.

import AppKit
import BrightnessCore
import Foundation

struct Options {
    var curve = BrightnessCurve.linear
    var check = false
}

func parseOptions(_ arguments: [String]) -> Options {
    var options = Options()
    var remaining = arguments[...]
    while let argument = remaining.popFirst() {
        switch argument {
        case "--check":
            options.check = true
        case "--curve":
            guard let text = remaining.popFirst(), let curve = BrightnessCurve(parsing: text) else { usage() }
            options.curve = curve
        default:
            usage()
        }
    }
    return options
}

func usage() -> Never {
    fail("usage: dellbrightnessd [--curve mac:dell,...] [--check], for example --curve 0:0,0.5:20,1:100")
}

setvbuf(stdout, nil, _IOLBF, 0)

let options = parseOptions(Array(CommandLine.arguments.dropFirst()))
if options.check {
    print("curve \(options.curve)")
    exit(0)
}

let ddpmRunning = NSWorkspace.shared.runningApplications.contains { app in
    let name = app.localizedName ?? ""
    return name.contains("DDPM") || name.contains("Dell Display")
}
if ddpmRunning { note("DDPM is running and may change the Dell's brightness too; quit it to avoid conflicts") }

let service = Service(curve: options.curve)
service.start()

// Keeps the run loop waiting even before anything else is registered, such as at login
// with the lid closed.
RunLoop.main.add(NSMachPort(), forMode: .default)
RunLoop.main.run()
