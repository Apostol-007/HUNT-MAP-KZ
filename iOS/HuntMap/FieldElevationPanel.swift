import SwiftUI
import Charts

struct FieldElevationPanel: View {
    let track: Track?
    private struct Sample: Identifiable {
        let id: Int
        let segment: Int
        let altitude: Double
    }
    private var samples: [Sample] {
        var segment = 0
        var output: [Sample] = []
        let fixes = track?.fixes ?? []
        for (index, fix) in fixes.enumerated() {
            if fix.segmentStart == true || (index > 0 && fix.timestamp.timeIntervalSince(fixes[index - 1].timestamp) > 120) { segment += 1 }
            guard let accuracy = fix.verticalAccuracy, accuracy >= 0, accuracy <= 30, fix.altitude.isFinite else {
                segment += 1
                continue
            }
            output.append(Sample(id: index, segment: segment, altitude: fix.altitude))
        }
        return output
    }
    var body: some View {
        let points = samples
        let stats = track?.statistics
        VStack(alignment: .leading, spacing: 10) {
            Text("Профиль записанных высот").font(.headline)
            HStack {
                Label(stats?.ascent.map { String(format: "%.0f м", $0) } ?? "—", systemImage: "arrow.up.right")
                    .foregroundStyle(.green)
                Spacer()
                Label(stats?.descent.map { String(format: "%.0f м", $0) } ?? "—", systemImage: "arrow.down.right")
                    .foregroundStyle(.orange)
            }.monospacedDigit()
            if points.count >= 2 {
                Chart(points) { point in
                    LineMark(x: .value("GPS-замер", point.id), y: .value("Высота, м", point.altitude), series: .value("Сегмент", point.segment))
                        .foregroundStyle(.green)
                }.frame(height: 140).chartYAxis { AxisMarks(position: .leading) }
            } else {
                Text("Нужны точные GPS-замеры высоты во время записи трека.").font(.caption).foregroundStyle(.secondary)
            }
            Text("Фактические замеры, не прогноз высот впереди.").font(.caption).foregroundStyle(.secondary)
        }.huntSurface()
    }
}
