import Foundation

/// Reject physically implausible fixes before they reach navigation, recording or zone monitoring.
public struct GPSContinuityFilter {
    private var accepted: GPSFix?
    private var candidate: GPSFix?
    public private(set) var reacquired = false
    public init() {}
    public mutating func accept(_ fix: GPSFix) -> Bool {
        reacquired = false
        guard fix.position.valid, fix.accuracyMeters.isFinite,
              (0...100).contains(fix.accuracyMeters),
              fix.timestamp.timeIntervalSinceReferenceDate.isFinite else { return false }
        guard let previous = accepted else { accepted = fix; return true }
        let dt = fix.timestamp.timeIntervalSince(previous.timestamp)
        guard dt > 0 else { return false }
        if dt > 120 || plausible(from: previous, to: fix) {
            reacquired = dt > 120
            accepted = fix
            candidate = nil
            return true
        }
        // Allow reacquisition after two mutually consistent, independent fixes.
        if let pending = candidate,
           fix.timestamp.timeIntervalSince(pending.timestamp) >= 1,
           fix.timestamp.timeIntervalSince(pending.timestamp) <= 15,
           plausible(from: pending, to: fix),
           GeoMath.meters(pending.position, fix.position) <= pending.accuracyMeters + fix.accuracyMeters + 30 {
            reacquired = true
            accepted = fix
            candidate = nil
            return true
        }
        candidate = fix
        return false
    }
    private func plausible(from a: GPSFix, to b: GPSFix) -> Bool {
        let dt = b.timestamp.timeIntervalSince(a.timestamp)
        return dt > 0 && GeoMath.meters(a.position, b.position) <= 80 * dt + a.accuracyMeters + b.accuracyMeters
    }
}
