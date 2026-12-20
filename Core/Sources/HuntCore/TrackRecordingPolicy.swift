import Foundation

/// Decides which fixes of a continuous 1 Hz stream become recorded track points.
public enum TrackRecordingPolicy {
    /// Keeps a standing hunter's track continuous: gaps above 120 s split a segment.
    public static let keepAlive: TimeInterval = 60
    public static func shouldStore(distance: Double, elapsed: TimeInterval, minimumDistance: Double) -> Bool {
        guard distance.isFinite, elapsed.isFinite, elapsed >= 1 else { return false }
        return distance >= minimumDistance || elapsed >= keepAlive
    }
}
