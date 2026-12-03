// DDC/CI to the external display: IOAVService on Apple silicon, the graphics driver's
// I2C interface on Intel. Same code as DellBrightnessProbe.swift, which validated it.

import CoreGraphics
import Foundation
import IOKit
import IOKit.graphics
import IOKit.i2c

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
