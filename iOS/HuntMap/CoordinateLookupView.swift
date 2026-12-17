import SwiftUI
import HuntCore

struct CoordinateLookupView: View {
    let onFind: (GeoPoint) -> Void
    @State private var latitude = ""
    @State private var longitude = ""
    private func parse(_ text: String, limit: Double) -> Double? {
        guard let n = Double(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")), n.isFinite, abs(n) <= limit else { return nil }
        return n
    }
    private var point: GeoPoint? {
        guard let lat = parse(latitude, limit: 90), let lon = parse(longitude, limit: 180) else { return nil }
        return GeoPoint(lat, lon)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Поиск по координатам · WGS 84").font(.headline)
            TextField("Широта: 43.256700", text: $latitude).keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
            TextField("Долгота: 76.928400", text: $longitude).keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
            if point == nil && (!latitude.isEmpty || !longitude.isEmpty) {
                Text("Широта: −90…90, долгота: −180…180").font(.caption).foregroundStyle(.orange)
            }
            Button { if let point { onFind(point) } } label: {
                Label("Найти на карте", systemImage: "mappin.and.ellipse").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).disabled(point == nil)
        }.huntSurface()
    }
}
