import Foundation

public enum CoordinateParser {
    public static func component(_ input: String, latitude: Bool) -> Double? {
        let limit = latitude ? 90.0 : 180.0
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            .replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: ",", with: ".")
        var hemisphere: Character?
        let allowed = latitude ? "NSСЮ" : "EWВЗ"
        if let first = text.first, allowed.contains(first) {
            hemisphere = first
            text.removeFirst()
        }
        if let last = text.last, allowed.contains(last) {
            guard hemisphere == nil else { return nil }
            hemisphere = last
            text.removeLast()
        }
        for symbol in ["°", "º", "′", "’", "'", "″", "”", "\""] {
            text = text.replacingOccurrences(of: symbol, with: " ")
        }
        let parts = text.split(whereSeparator: { $0.isWhitespace })
        guard (1...3).contains(parts.count), let degrees = Double(parts[0]), degrees.isFinite else { return nil }
        var minutes = 0.0, seconds = 0.0
        if parts.count >= 2 {
            guard degrees.rounded(.towardZero) == degrees, let value = Double(parts[1]), value.isFinite, value >= 0, value < 60 else { return nil }
            minutes = value
        }
        if parts.count == 3 {
            guard minutes.rounded(.towardZero) == minutes, let value = Double(parts[2]), value.isFinite, value >= 0, value < 60 else { return nil }
            seconds = value
        }
        let magnitude = abs(degrees) + minutes / 60 + seconds / 3600
        guard magnitude <= limit else { return nil }
        let negative = parts[0].hasPrefix("-")
        if let hemisphere {
            let southWest = "SWЮЗ".contains(hemisphere)
            guard !negative || southWest else { return nil }
            return southWest ? -magnitude : magnitude
        }
        return negative ? -magnitude : magnitude
    }

    public static func point(latitude: String, longitude: String) -> GeoPoint? {
        guard let lat = component(latitude, latitude: true), let lon = component(longitude, latitude: false) else { return nil }
        return GeoPoint(lat, lon)
    }
}
