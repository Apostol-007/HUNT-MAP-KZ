import SwiftUI
import HuntCore

struct CoordinateLookupView: View {
    let onFind: (GeoPoint) -> Void
    @State private var latitude = ""
    @State private var longitude = ""
    private var point: GeoPoint? {
        CoordinateParser.point(latitude: latitude, longitude: longitude)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Поиск по координатам · WGS 84").font(.headline)
            Text("DD, DDM, DMS · например 43°15′24.12″ N").font(.caption).foregroundStyle(.secondary)
            TextField("Широта: 43.256700", text: $latitude).textInputAutocapitalization(.characters).autocorrectionDisabled().textFieldStyle(.roundedBorder)
            TextField("Долгота: 76.928400", text: $longitude).textInputAutocapitalization(.characters).autocorrectionDisabled().textFieldStyle(.roundedBorder)
            if point == nil && (!latitude.isEmpty || !longitude.isEmpty) {
                Text("Широта: −90…90, долгота: −180…180").font(.caption).foregroundStyle(.orange)
            }
            Button { if let point { onFind(point) } } label: {
                Label("Найти на карте", systemImage: "mappin.and.ellipse").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).disabled(point == nil)
        }.huntSurface()
    }
}
