import Foundation

/// Bearings are relative to true north. A magnetic heading must not be mixed
/// with a geographic azimuth without a known declination.
public enum FieldNavigation {
    public static func bearing(from a: GeoPoint, to b: GeoPoint) -> Double? {
        guard a.valid, b.valid, GeoMath.meters(a,b) > 0.1 else { return nil }
        let p = a.latitude * .pi / 180, q = b.latitude * .pi / 180
        let d = (b.longitude-a.longitude) * .pi / 180
        let x = sin(d)*cos(q), y = cos(p)*sin(q)-sin(p)*cos(q)*cos(d)
        guard hypot(x,y) > 1e-12 else { return nil }
        return normalized(atan2(x,y)*180 / .pi)
    }
    private static func normalized(_ angle: Double) -> Double {
        let value = angle.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value+360 : value
    }
    public static func relativeTurn(target: Double, heading: Double) -> Double? {
        guard target.isFinite, heading.isFinite, (0...360).contains(target), (0...360).contains(heading) else { return nil }
        return normalized(target-heading+180)-180
    }
    public static func returnDuration(distance: Double, movingSpeed: Double?, movingSeconds: Double, hasGap: Bool) -> TimeInterval? {
        guard !hasGap, distance.isFinite, distance >= 15, movingSeconds.isFinite, movingSeconds >= 120,
              let speed = movingSpeed, speed.isFinite, speed >= 0.5, speed <= 80 else { return nil }
        return distance/speed
    }
}
