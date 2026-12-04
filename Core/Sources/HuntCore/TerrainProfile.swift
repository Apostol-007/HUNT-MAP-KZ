import Foundation

/// Distances along the supplied path, with explicit missing terrain samples.
public struct TerrainProfile: Sendable {
    public struct Station: Sendable {
        public let point: GeoPoint
        public let distance: Double
    }
    public struct Sample: Sendable {
        public let distance: Double
        public let elevation: Double?
        public init(distance: Double, elevation: Double?) {
            self.distance = distance
            self.elevation = elevation
        }
    }
    public let samples: [Sample]
    public init(samples: [Sample]) { self.samples = samples }
    public var minimum: Double? { samples.compactMap(\.elevation).min() }
    public var maximum: Double? { samples.compactMap(\.elevation).max() }
    public var knownCount: Int { samples.filter { $0.elevation != nil }.count }
    /// Grade in percent between adjacent known samples; never crosses NoData.
    public var grades: [Double] {
        zip(samples, samples.dropFirst()).compactMap { a, b in
            guard let low = a.elevation, let high = b.elevation,
                  low.isFinite, high.isFinite else { return nil }
            let run = b.distance - a.distance
            guard run.isFinite, run > 0 else { return nil }
            return (high - low) / run * 100
        }
    }
    public var ascent: Double {
        zip(samples, samples.dropFirst()).reduce(0) { sum, pair in
            guard let a = pair.0.elevation, let b = pair.1.elevation else { return sum }
            return sum + max(0, b-a)
        }
    }
    public var descent: Double {
        zip(samples, samples.dropFirst()).reduce(0) { sum, pair in
            guard let a = pair.0.elevation, let b = pair.1.elevation else { return sum }
            return sum + max(0, a-b)
        }
    }
    public static func stations(points: [GeoPoint], limit: Int = 512) throws -> [Station] {
        guard points.count >= 2, limit >= 2, points.allSatisfy(\.valid) else { return [] }
        var cumulative = [0.0]
        for index in 1..<points.count {
            if index % 1024 == 0 { try Task.checkCancellation() }
            cumulative.append(cumulative.last! + GeoMath.meters(points[index-1], points[index]))
        }
        guard let total = cumulative.last, total.isFinite, total > 0 else { return [] }
        let count = min(limit, max(2, Int(min(Double(limit-1), ceil(total/30)))+1))
        var result: [Station] = []
        var segment = 1
        for index in 0..<count {
            try Task.checkCancellation()
            let distance = total * Double(index) / Double(count-1)
            while segment < points.count-1 && cumulative[segment] < distance { segment += 1 }
            let a = points[segment-1], b = points[segment]
            let length = cumulative[segment]-cumulative[segment-1]
            let fraction = length > 0 ? (distance-cumulative[segment-1])/length : 0
            let delta = (b.longitude-a.longitude+540).truncatingRemainder(dividingBy: 360)-180
            let lon = (a.longitude+delta*fraction+540).truncatingRemainder(dividingBy: 360)-180
            result.append(Station(point: GeoPoint(a.latitude+(b.latitude-a.latitude)*fraction, lon), distance: distance))
        }
        return result
    }
}
