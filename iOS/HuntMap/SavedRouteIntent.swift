import Foundation
import HuntCore

struct SavedRouteIntent: Codable {
    let destination: GeoPoint
    let title: String
    let stops: [GeoPoint]
    let mode: OfflineRouteGraph.TravelMode
    private static let key = "hunt.route.intent.v1"
    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
    static func load() -> Self? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let item = try? JSONDecoder().decode(Self.self, from: data),
              item.destination.valid, item.stops.count <= 8, item.stops.allSatisfy(\.valid) else { return nil }
        return item
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
