// DellBrightnessProbe: hardware checks to run before building dellbrightnessd.
//
// Build:
//   swiftc -O DellBrightnessProbe.swift -o dellbrightness-probe
//
// Usage:
//   dellbrightness-probe ddc [0-100]
//       Read the Dell's brightness over DDC/CI. With a value, write it,
//       read it back, then restore the original.
//   dellbrightness-probe watch [--reregister-on-wake]
//       Log built-in display brightness from the DisplayServices callback and
//       from a 250 ms poll, plus sleep, wake and display changes.
//       Ctrl-C prints a summary for each phase.
//
// DisplayServices and IOAVService (Apple silicon) are private APIs, loaded with dlsym.
// Intel Macs reach DDC/CI through the graphics driver's public I2C interface.
// DDC packets and timings follow MonitorControl's Arm64DDC.swift and IntelDDC.swift;
// the Intel reply delay follows Lunar's DDC.c.

import AppKit
import CoreGraphics
import Foundation
import IOKit
import IOKit.graphics
import IOKit.i2c

// MARK: - Private symbols

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func symbol<T>(_ library: String, _ name: String, as type: T.Type) -> T? {
    guard let handle = dlopen(library, RTLD_NOW), let pointer = dlsym(handle, name) else { return nil }
    return unsafeBitCast(pointer, to: type)
}

func requiredSymbol<T>(_ library: String, _ name: String, as type: T.Type) -> T {
    guard let function = symbol(library, name, as: type) else { fail("\(name) not found in \(library)") }
    return function
}

enum DisplayServices {
    typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    typealias Register = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback) -> Int32
    typealias Unregister = @convention(c) (CGDirectDisplayID, CGDirectDisplayID) -> Int32
    typealias HasAmbientLightCompensation = @convention(c) (CGDirectDisplayID) -> Bool
    typealias AmbientLightCompensationEnabled = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Bool>) -> Int32

    private static let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let getBrightness = requiredSymbol(path, "DisplayServicesGetBrightness", as: GetBrightness.self)
    static let register = requiredSymbol(path, "DisplayServicesRegisterForBrightnessChangeNotifications", as: Register.self)
    static let unregister = requiredSymbol(path, "DisplayServicesUnregisterForBrightnessChangeNotifications", as: Unregister.self)
    private static let hasAmbientLightCompensation = symbol(path, "DisplayServicesHasAmbientLightCompensation", as: HasAmbientLightCompensation.self)
    private static let ambientLightCompensationEnabled = symbol(path, "DisplayServicesAmbientLightCompensationEnabled", as: AmbientLightCompensationEnabled.self)

    static func brightness(_ display: CGDirectDisplayID) -> Float? {
        var value: Float = 0
        return getBrightness(display, &value) == 0 ? value : nil
    }

    /// "on", "off", "not available" or "unknown".
    static func autoBrightness(_ display: CGDirectDisplayID) -> String {
        guard let hasCompensation = hasAmbientLightCompensation,
              let compensationEnabled = ambientLightCompensationEnabled else { return "unknown" }
        guard hasCompensation(display) else { return "not available" }
        var enabled = false
        guard compensationEnabled(display, &enabled) == 0 else { return "unknown" }
        return enabled ? "on" : "off"
    }
}

// MARK: - DDC/CI

#if arch(arm64)

// Apple silicon: IOAVService on each external display port.
struct DDCChannel {
    typealias CreateWithService = @convention(c) (UnsafeRawPointer?, io_service_t) -> UnsafeMutableRawPointer?
    typealias TransferI2C = @convention(c) (UnsafeMutableRawPointer, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    private static let path = "/System/Library/Frameworks/IOKit.framework/IOKit"
    private static let createWithService = requiredSymbol(path, "IOAVServiceCreateWithService", as: CreateWithService.self)
    private static let writeI2C = requiredSymbol(path, "IOAVServiceWriteI2C", as: TransferI2C.self)
    private static let readI2C = requiredSymbol(path, "IOAVServiceReadI2C", as: TransferI2C.self)

    private static let chipAddress: UInt32 = 0x37  // 0x6E on the wire
    private static let hostAddress: UInt8 = 0x51   // sent as the I2C data address
    private static let luminance: UInt8 = 0x10     // VCP code for brightness

    let port: Int
    let service: AnyObject  // IOAVService; ARC releases it

    /// One channel per external display port, in IORegistry order.
    static func external() -> [DDCChannel] {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceNameMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var channels: [DDCChannel] = []
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            let property = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)
            let location = property?.takeRetainedValue() as? String
            if location == "External", let service = createWithService(nil, entry) {
                let object = Unmanaged<AnyObject>.fromOpaque(service).takeRetainedValue()
                channels.append(DDCChannel(port: channels.count, service: object))
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return channels
    }

    func readBrightness() -> (current: UInt16, max: UInt16)? {
        let body: [UInt8] = [0x82, 0x01, Self.luminance]
        let request = body + [checksum(0x6E, body)]  // MonitorControl leaves 0x51 out of read requests
        for _ in 1...5 {
            _ = send(request)
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: 11)
            let status = reply.withUnsafeMutableBytes {
                Self.readI2C(pointer, Self.chipAddress, 0, $0.baseAddress!, UInt32($0.count))
            }
            if status == 0, checksum(0x50, reply.dropLast()) == reply[10], reply[4] == Self.luminance {
                return (current: UInt16(reply[8]) << 8 | UInt16(reply[9]), max: UInt16(reply[6]) << 8 | UInt16(reply[7]))
            }
            usleep(20_000)
        }
        return nil
    }

    func writeBrightness(_ value: UInt16) -> Bool {
        let body: [UInt8] = [0x84, 0x03, Self.luminance, UInt8(value >> 8), UInt8(value & 0xFF)]
        return send(body + [checksum(0x6E ^ Self.hostAddress, body)])
    }

    /// Sends the packet twice, 10 ms apart, as MonitorControl does.
    private func send(_ packet: [UInt8]) -> Bool {
        var bytes = packet
        var accepted = false
        for _ in 1...2 {
            usleep(10_000)
            let status = bytes.withUnsafeMutableBytes {
                Self.writeI2C(pointer, Self.chipAddress, UInt32(Self.hostAddress), $0.baseAddress!, UInt32($0.count))
            }
            accepted = status == 0
        }
        return accepted
    }

    private var pointer: UnsafeMutableRawPointer { Unmanaged.passUnretained(service).toOpaque() }
}

#else

// Intel: the graphics driver's I2C interface on the external display's framebuffer.
final class DDCChannel {
    // Lunar's DDC.c warns that too short a reply delay can panic some GPU drivers;
    // 30 ms is the delay it gives AMD GPUs, the slowest to answer.
    private static let replyDelay: UInt64 = 30_000_000  // nanoseconds
    private static let luminance: UInt8 = 0x10          // VCP code for brightness

    let port: Int
    private let framebuffer: io_service_t
    private let replyType: IOOptionBits

    private init(port: Int, framebuffer: io_service_t, replyType: IOOptionBits) {
        self.port = port
        self.framebuffer = framebuffer
        self.replyType = replyType
    }

    deinit { IOObjectRelease(framebuffer) }

    /// One channel per external display, matched to its framebuffer by vendor, product and serial number.
    static func external() -> [DDCChannel] {
        guard let replyType = supportedReplyType() else { return [] }
        let displays = onlineDisplays().filter { CGDisplayIsBuiltin($0) == 0 }
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOFramebuffer"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var channels: [DDCChannel] = []
        var framebuffer = IOIteratorNext(iterator)
        while framebuffer != 0 {
            let candidate = framebuffer
            if displays.contains(where: { matches(candidate, $0) }) {
                channels.append(DDCChannel(port: channels.count, framebuffer: candidate, replyType: replyType))
            } else {
                IOObjectRelease(candidate)
            }
            framebuffer = IOIteratorNext(iterator)
        }
        return channels
    }

    func readBrightness() -> (current: UInt16, max: UInt16)? {
        let body: [UInt8] = [0x51, 0x82, 0x01, Self.luminance]
        let request = body + [checksum(0x6E, body)]
        for _ in 1...5 {
            if let reply = send(request, replyBytes: 11),
               checksum(0x50, reply.dropLast()) == reply[10], reply[2] == 0x02, reply[4] == Self.luminance {
                return (current: UInt16(reply[8]) << 8 | UInt16(reply[9]), max: UInt16(reply[6]) << 8 | UInt16(reply[7]))
            }
            usleep(40_000)  // DDC/CI error recovery time
        }
        return nil
    }

    func writeBrightness(_ value: UInt16) -> Bool {
        let body: [UInt8] = [0x51, 0x84, 0x03, Self.luminance, UInt8(value >> 8), UInt8(value & 0xFF)]
        let packet = body + [checksum(0x6E, body)]
        var accepted = false
        for _ in 1...2 {  // sent twice, 10 ms apart, as MonitorControl does
            usleep(10_000)
            accepted = send(packet, replyBytes: 0) != nil
        }
        return accepted
    }

    /// Tries each I2C bus of the framebuffer until one accepts the request. Returns the reply bytes.
    private func send(_ packet: [UInt8], replyBytes: Int) -> [UInt8]? {
        var busCount: IOItemCount = 0
        guard IOFBGetI2CInterfaceCount(framebuffer, &busCount) == KERN_SUCCESS else { return nil }
        for bus in 0..<busCount {
            var interface: io_service_t = 0
            guard IOFBCopyI2CInterfaceForBus(framebuffer, IOOptionBits(bus), &interface) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(interface) }
            var handle: IOI2CConnectRef?
            guard IOI2CInterfaceOpen(interface, 0, &handle) == KERN_SUCCESS, let connect = handle else { continue }
            defer { IOI2CInterfaceClose(connect, 0) }

            var outgoing = packet
            var reply = [UInt8](repeating: 0, count: Swift.max(replyBytes, 1))
            let accepted: Bool = outgoing.withUnsafeMutableBytes { sendBuffer in
                reply.withUnsafeMutableBytes { replyBuffer -> Bool in
                    var request = IOI2CRequest()
                    request.sendAddress = 0x6E
                    request.sendTransactionType = IOOptionBits(kIOI2CSimpleTransactionType)
                    request.sendBuffer = vm_address_t(bitPattern: sendBuffer.baseAddress)
                    request.sendBytes = UInt32(sendBuffer.count)
                    if replyBytes > 0 {
                        request.minReplyDelay = Self.replyDelay
                        request.replyAddress = 0x6F
                        request.replySubAddress = 0x51
                        request.replyTransactionType = replyType
                        request.replyBuffer = vm_address_t(bitPattern: replyBuffer.baseAddress)
                        request.replyBytes = UInt32(replyBytes)
                    } else {
                        request.replyTransactionType = IOOptionBits(kIOI2CNoTransactionType)
                    }
                    return IOI2CSendRequest(connect, 0, &request) == KERN_SUCCESS && request.result == KERN_SUCCESS
                }
            }
            if accepted { return replyBytes > 0 ? reply : [] }
        }
        return nil
    }

    private static func matches(_ framebuffer: io_service_t, _ display: CGDirectDisplayID) -> Bool {
        let created = IODisplayCreateInfoDictionary(framebuffer, IOOptionBits(kIODisplayOnlyPreferredName))
        guard let info = created?.takeRetainedValue() as NSDictionary? else { return false }
        func number(_ key: String) -> UInt32 { (info[key] as? NSNumber)?.uint32Value ?? 0 }
        return number(kDisplayVendorID) == CGDisplayVendorNumber(display)
            && number(kDisplayProductID) == CGDisplayModelNumber(display)
            && number(kDisplaySerialNumber) == CGDisplaySerialNumber(display)
    }

    /// Prefers the DDC/CI reply transaction when the driver offers it, as MonitorControl and Lunar do.
    private static func supportedReplyType() -> IOOptionBits? {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceNameMatching("IOFramebufferI2CInterface"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var service = IOIteratorNext(iterator)
        while service != 0 {
            let property = IORegistryEntryCreateCFProperty(service, kIOI2CTransactionTypesKey as CFString, kCFAllocatorDefault, 0)
            let types = (property?.takeRetainedValue() as? NSNumber)?.uint64Value ?? 0
            IOObjectRelease(service)
            if types & (1 << UInt64(kIOI2CDDCciReplyTransactionType)) != 0 { return IOOptionBits(kIOI2CDDCciReplyTransactionType) }
            if types & (1 << UInt64(kIOI2CSimpleTransactionType)) != 0 { return IOOptionBits(kIOI2CSimpleTransactionType) }
            service = IOIteratorNext(iterator)
        }
        return nil
    }
}

#endif

extension DDCChannel {
    /// The first external display that answers a brightness read.
    static func firstAnswering() -> (channel: DDCChannel, current: UInt16, max: UInt16)? {
        for channel in external() {
            if let reading = channel.readBrightness() { return (channel, reading.current, reading.max) }
        }
        return nil
    }
}

func checksum<Bytes: Sequence>(_ seed: UInt8, _ bytes: Bytes) -> UInt8 where Bytes.Element == UInt8 {
    bytes.reduce(seed, ^)
}

// MARK: - Displays

func onlineDisplays() -> [CGDirectDisplayID] {
    var displays = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return [] }
    return Array(displays.prefix(Int(count)))
}

func describe(_ display: CGDirectDisplayID) -> String {
    let kind = CGDisplayIsBuiltin(display) != 0 ? "built-in" : "external"
    let vendor = CGDisplayVendorNumber(display)
    let maker = vendor == 0x10AC ? "Dell" : String(format: "vendor 0x%04X", vendor)
    return "display \(display): \(kind), \(maker), model 0x\(String(CGDisplayModelNumber(display), radix: 16))"
}

func milliseconds(since start: Date) -> Int {
    Int(Date().timeIntervalSince(start) * 1000)
}

// MARK: - ddc

func runDDC(value argument: String?) {
    onlineDisplays().forEach { print(describe($0)) }
    let ddpmRunning = NSWorkspace.shared.runningApplications.contains { app in
        let name = app.localizedName ?? ""
        return name.contains("DDPM") || name.contains("Dell Display")
    }
    if ddpmRunning { print("note: DDPM is running and may talk to the monitor at the same time; quit it if results look flaky") }

    let channels = DDCChannel.external()
    guard !channels.isEmpty else { fail("found no DDC channel to an external display") }

    var answering: (channel: DDCChannel, original: UInt16)?
    for channel in channels {
        let started = Date()
        if let reading = channel.readBrightness() {
            print("port \(channel.port): brightness \(reading.current)/\(reading.max), read took \(milliseconds(since: started)) ms")
            if answering == nil { answering = (channel, reading.current) }
        } else {
            print("port \(channel.port): no DDC reply")
        }
    }

    guard let argument else { return }
    guard let target = UInt16(argument), target <= 100 else { fail("value must be 0-100") }
    guard let dell = answering else { fail("no port answered; check that DDC/CI is on in the Dell's menu and the cable goes straight to the Mac") }

    let started = Date()
    let sent = dell.channel.writeBrightness(target)
    print("write \(target): \(sent ? "sent" : "failed"), took \(milliseconds(since: started)) ms")
    sleep(2)
    print("read back: \(dell.channel.readBrightness().map { String($0.current) } ?? "no reply")")
    _ = dell.channel.writeBrightness(dell.original)
    sleep(1)
    print("restored \(dell.original), read back: \(dell.channel.readBrightness().map { String($0.current) } ?? "no reply")")
}

// MARK: - watch

final class Watcher {
    static var current: Watcher?

    private static let brightnessChanged: CFNotificationCallback = { _, _, _, _, userInfo in
        let value = (userInfo as NSDictionary?)?["value"] as? Double
        DispatchQueue.main.async { Watcher.current?.callbackFired(value) }
    }

    private struct Phase {
        let label: String
        let startedAt = Date()
        var callbacks = 0
        var pollChanges = 0
        var withoutCallback = 0
    }

    private let display: CGDirectDisplayID
    private let reregisterOnWake: Bool
    private let startedAt = Date()
    private var phases: [Phase] = []
    private var ddcAtStart: DDCChannel?
    private var lastPolled: Float?
    private var lastCallbackAt: Date?
    private var lastTick = Date()

    init(display: CGDirectDisplayID, reregisterOnWake: Bool) {
        self.display = display
        self.reregisterOnWake = reregisterOnWake
    }

    func start() {
        log("info", "\(describe(display)), auto-brightness \(DisplayServices.autoBrightness(display))")
        startPhase("start")
        register()
        if let found = DDCChannel.firstAnswering() {
            ddcAtStart = found.channel
            log("ddc", "port \(found.channel.port) answers, brightness \(found.current)/\(found.max)")
        } else {
            log("ddc", "no external display answered; skipping DDC checks after wake")
        }

        _ = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [unowned self] _ in self.poll() }
        observeWorkspace()
        CGDisplayRegisterReconfigurationCallback({ changed, flags, _ in
            guard !flags.contains(.beginConfigurationFlag) else { return }
            DispatchQueue.main.async { Watcher.current?.displayChanged(changed, flags) }
        }, nil)
    }

    func stop() {
        _ = DisplayServices.unregister(display, display)
        printSummary()
    }

    func callbackFired(_ value: Double?) {
        lastCallbackAt = Date()
        phases[phases.count - 1].callbacks += 1
        log("callback", value.map { String(format: "%.4f", $0) } ?? "no value in userInfo")
    }

    func displayChanged(_ changed: CGDirectDisplayID, _ flags: CGDisplayChangeSummaryFlags) {
        let name = changed == display ? "built-in" : "display \(changed)"
        if flags.contains(.addFlag) {
            log("display", "\(name) added")
        } else if flags.contains(.removeFlag) {
            log("display", "\(name) removed")
        } else {
            log("display", "\(name) reconfigured")
        }
    }

    private func register() {
        let result = DisplayServices.register(display, display, Watcher.brightnessChanged)
        log("info", "registered for brightness notifications, result \(result)")
    }

    private func observeWorkspace() {
        let events: [(name: NSNotification.Name, label: String, isWake: Bool)] = [
            (NSWorkspace.willSleepNotification, "system will sleep", false),
            (NSWorkspace.didWakeNotification, "system did wake", true),
            (NSWorkspace.screensDidSleepNotification, "screens did sleep", false),
            (NSWorkspace.screensDidWakeNotification, "screens did wake", true),
        ]
        for event in events {
            _ = NSWorkspace.shared.notificationCenter.addObserver(forName: event.name, object: nil, queue: .main) { [unowned self] _ in
                self.log("event", event.label)
                if event.isWake { self.woke(event.label) }
            }
        }
    }

    private func poll() {
        let now = Date()
        let paused = now.timeIntervalSince(lastTick)
        lastTick = now
        if paused > 5 {
            log("event", "timer paused for \(Int(paused)) s, so the Mac was asleep")
            woke("timer pause")
        }

        guard let value = DisplayServices.brightness(display) else { return }
        defer { lastPolled = value }
        guard let previous = lastPolled, abs(value - previous) >= 0.0001 else { return }

        let callbackSeen = lastCallbackAt.map { now.timeIntervalSince($0) <= 1 } ?? false
        phases[phases.count - 1].pollChanges += 1
        if !callbackSeen { phases[phases.count - 1].withoutCallback += 1 }
        log("poll", String(format: "%.4f", Double(value)) + (callbackSeen ? "" : "   <- no callback in the last second"))
    }

    /// Several wake signals arrive together; the first one starts a phase.
    private func woke(_ reason: String) {
        guard let latest = phases.last, Date().timeIntervalSince(latest.startedAt) > 15 else { return }
        startPhase("after \(reason)")
        if reregisterOnWake {
            log("info", "unregistered, result \(DisplayServices.unregister(display, display))")
            register()
        }
        for delay in [3.0, 10.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [unowned self] in self.checkDDC(after: delay) }
        }
    }

    private func checkDDC(after delay: Double) {
        guard let channel = ddcAtStart else { return }
        let old = channel.readBrightness().map { String($0.current) } ?? "no reply"
        let fresh = DDCChannel.firstAnswering().map { String($0.current) } ?? "no reply"
        log("ddc", "\(Int(delay)) s after wake: handle from start \(old), new handle \(fresh)")
    }

    private func startPhase(_ label: String) {
        phases.append(Phase(label: label))
        log("phase", label)
    }

    private func printSummary() {
        print("\nphase                   callbacks  poll changes  without callback  verdict")
        for phase in phases {
            let counts = String(format: "%9ld  %12ld  %16ld", phase.callbacks, phase.pollChanges, phase.withoutCallback)
            print(phase.label.padding(toLength: 24, withPad: " ", startingAt: 0) + counts + "  " + verdict(phase))
        }
    }

    private func verdict(_ phase: Phase) -> String {
        if phase.pollChanges == 0 { return "no brightness changes" }
        if phase.callbacks == 0 { return "callback silent" }
        return phase.withoutCallback == 0 ? "callback kept up" : "callback missed \(phase.withoutCallback)"
    }

    private func log(_ kind: String, _ message: String) {
        let elapsed = String(format: "%9.3f", Date().timeIntervalSince(startedAt))
        print("\(elapsed)  \(kind.padding(toLength: 8, withPad: " ", startingAt: 0))  \(message)")
    }
}

func runWatch(reregisterOnWake: Bool) {
    guard let builtIn = onlineDisplays().first(where: { CGDisplayIsBuiltin($0) != 0 }) else {
        fail("no built-in display online; open the lid")
    }
    let watcher = Watcher(display: builtIn, reregisterOnWake: reregisterOnWake)
    Watcher.current = watcher
    watcher.start()

    signal(SIGINT, SIG_IGN)
    let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
    interrupt.setEventHandler {
        watcher.stop()
        exit(0)
    }
    interrupt.resume()
    RunLoop.main.run()
}

// MARK: - main

setvbuf(stdout, nil, _IOLBF, 0)

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first ?? "" {
case "ddc":
    runDDC(value: arguments.dropFirst().first)
case "watch":
    runWatch(reregisterOnWake: arguments.contains("--reregister-on-wake"))
default:
    print("usage: dellbrightness-probe ddc [0-100] | watch [--reregister-on-wake]")
    exit(2)
}
