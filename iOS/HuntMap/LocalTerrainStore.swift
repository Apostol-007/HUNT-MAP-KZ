import Foundation
import HuntCore

actor LocalTerrainStore {
    static let shared = LocalTerrainStore()
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SRTM", isDirectory: true)
    func install(_ source: URL) throws {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        guard let origin = HGTGrid.origin(filename: source.lastPathComponent),
              let filename = HGTGrid.filename(at: origin),
              let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              HGTGrid.dimension(bytes: size) != nil else {
            throw NSError(domain: "LocalTerrain", code: 1, userInfo: [NSLocalizedDescriptionKey: "Неверное имя или размер SRTM HGT (1201² или 3601² отсчётов)"])
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.copyItem(at: source, to: temp)
        try Task.checkCancellation()
        let target = folder.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: target.path) {
            _ = try FileManager.default.replaceItemAt(target, withItemAt: temp)
        } else { try FileManager.default.moveItem(at: temp, to: target) }
    }
    func tileCount() -> Int {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { HGTGrid.origin(filename: $0.lastPathComponent) != nil }.count
    }
    func profile(points: [GeoPoint]) throws -> TerrainProfile {
        let stations = try TerrainProfile.stations(points: points)
        var currentName: String?
        var currentData: Data?
        var samples: [TerrainProfile.Sample] = []
        for station in stations {
            try Task.checkCancellation()
            guard let name = HGTGrid.filename(at: station.point),
                  let origin = HGTGrid.origin(filename: name) else {
                samples.append(.init(distance: station.distance, elevation: nil))
                continue
            }
            if currentName != name {
                currentName = name
                let url = folder.appendingPathComponent(name)
                currentData = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url, options: .mappedIfSafe) : nil
            }
            let height = currentData.flatMap { HGTGrid.elevation(data: $0, origin: origin, point: station.point) }
            samples.append(.init(distance: station.distance, elevation: height))
        }
        return TerrainProfile(samples: samples)
    }

    func elevation(at point: GeoPoint) throws -> Double? {
        guard let name = HGTGrid.filename(at: point), let origin = HGTGrid.origin(filename: name) else { return nil }
        let url = folder.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return HGTGrid.elevation(data: data, origin: origin, point: point)
    }
}
