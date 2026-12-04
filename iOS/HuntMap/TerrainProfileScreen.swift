import SwiftUI
import HuntCore

struct TerrainProfileScreen: View {
    let points: [GeoPoint]
    @Environment(\.dismiss) private var dismiss
    @State private var profile: TerrainProfile?
    @State private var error = ""
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("SRTM · EGM96 · локальные данные").font(.caption)
                    if let profile {
                        Text("Покрытие отсчётов: \(profile.knownCount)/\(profile.samples.count)").font(.headline)
                        if let low = profile.minimum, let high = profile.maximum {
                            Canvas { context, size in
                                let total = max(1, profile.samples.last?.distance ?? 1)
                                let range = max(1, high-low)
                                var path = Path()
                                var previous = false
                                for sample in profile.samples {
                                    guard let height = sample.elevation else { previous = false; continue }
                                    let p = CGPoint(x: sample.distance/total*size.width,
                                                    y: size.height-(height-low)/range*size.height)
                                    if previous { path.addLine(to: p) } else { path.move(to: p) }
                                    previous = true
                                }
                                context.stroke(path, with: .color(.green), lineWidth: 2)
                            }.frame(height: 180).accessibilityLabel("Профиль высот; пропуски не соединяются")
                            Text("Мин. \(Int(low.rounded())) м · Макс. \(Int(high.rounded())) м")
                            Text("Набор ≥ \(Int(profile.ascent.rounded())) м · Спуск ≥ \(Int(profile.descent.rounded())) м")
                            if let maximum = profile.grades.map(abs).max() {
                                Text(String(format: "Максимальный уклон между отсчётами: %.1f%%", maximum))
                            }
                            Text("Оценка по отсчётам; пропуски и мелкие перепады не учитываются. Уклон не является оценкой проходимости.").font(.caption)
                        } else { Text("Нет локальных высот для данного пути. Импортируйте HGT в менеджере офлайн-карт.") }
                    } else if !error.isEmpty { Text(error).foregroundStyle(.orange) }
                    else { ProgressView("Расчёт локального профиля…") }
                }.padding()
            }.navigationTitle("Профиль DEM")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
        }.task {
            do { profile = try await LocalTerrainStore.shared.profile(points: points) }
            catch is CancellationError {}
            catch { self.error = error.localizedDescription }
        }
    }
}
