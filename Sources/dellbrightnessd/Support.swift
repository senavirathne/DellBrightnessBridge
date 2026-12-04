import CoreGraphics
import Foundation
import os

private let logger = Logger(subsystem: "com.local.dellbrightnessd", category: "sync")
private let inTerminal = isatty(STDOUT_FILENO) != 0

/// Start, stop and error messages: kept in the unified log, and printed when run from Terminal.
func note(_ message: String) {
    logger.notice("\(message, privacy: .public)")
    show(message)
}

/// Each brightness write: visible in `log stream --level info`, and printed when run from Terminal.
func trace(_ message: String) {
    logger.info("\(message, privacy: .public)")
    show(message)
}

private func show(_ message: String) {
    guard inTerminal else { return }
    print("\(Date.now.formatted(date: .omitted, time: .standard))  \(message)")
}

func fail(_ message: String) -> Never {
    logger.error("\(message, privacy: .public)")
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

func onlineDisplays() -> [CGDirectDisplayID] {
    var displays = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return [] }
    return Array(displays.prefix(Int(count)))
}

func checksum<Bytes: Sequence>(_ seed: UInt8, _ bytes: Bytes) -> UInt8 where Bytes.Element == UInt8 {
    bytes.reduce(seed, ^)
}

/// Seconds on a clock that keeps counting while the Mac sleeps.
func monotonicSeconds() -> Double {
    Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
}
