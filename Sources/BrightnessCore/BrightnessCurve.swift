import Foundation

/// Maps the built-in display's brightness (0...1) to the Dell's (0...100)
/// by interpolating between calibration points.
public struct BrightnessCurve: Equatable, CustomStringConvertible {
    public struct Point: Equatable {
        public let mac: Double
        public let dell: Int

        public init(mac: Double, dell: Int) {
            self.mac = mac
            self.dell = dell
        }
    }

    /// The Dell follows the MacBook percentage for percentage.
    public static let linear = BrightnessCurve(points: [Point(mac: 0, dell: 0), Point(mac: 1, dell: 100)])!

    public let points: [Point]

    /// Needs at least two points, in increasing `mac` order, with `mac` in 0...1 and `dell` in 0...100.
    public init?(points: [Point]) {
        guard points.count >= 2,
              zip(points, points.dropFirst()).allSatisfy({ $0.mac < $1.mac }),
              points.allSatisfy({ (0...1).contains($0.mac) && (0...100).contains($0.dell) })
        else { return nil }
        self.points = points
    }

    /// Parses comma-separated `mac:dell` pairs, such as "0:0, 0.5:20, 1:100".
    public init?(parsing text: String) {
        var points: [Point] = []
        for pair in text.split(separator: ",") {
            let fields = pair.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count == 2, let mac = Double(fields[0]), let dell = Int(fields[1]) else { return nil }
            points.append(Point(mac: mac, dell: dell))
        }
        self.init(points: points)
    }

    /// Brightness outside the curve's range takes the nearest end point.
    public func dellBrightness(forMac mac: Double) -> Int {
        let first = points[0], last = points[points.count - 1]
        guard mac > first.mac else { return first.dell }
        guard mac < last.mac else { return last.dell }
        let upper = points.firstIndex { $0.mac >= mac }!
        let below = points[upper - 1], above = points[upper]
        let fraction = (mac - below.mac) / (above.mac - below.mac)
        return Int((Double(below.dell) + fraction * Double(above.dell - below.dell)).rounded())
    }

    /// The curve in `--curve` syntax.
    public var description: String {
        points.map { String(format: "%g:%ld", $0.mac, $0.dell) }.joined(separator: ",")
    }
}
