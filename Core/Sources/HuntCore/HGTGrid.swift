import Foundation

/// SRTM HGT: signed big-endian metres, north-to-south, west-to-east.
/// NoData (-32768) is never interpolated into a real elevation.
public enum HGTGrid {
    public static func dimension(bytes: Int) -> Int? {
        if bytes == 1201 * 1201 * 2 { return 1201 }
        if bytes == 3601 * 3601 * 2 { return 3601 }
        return nil
    }
    public static func origin(filename: String) -> GeoPoint? {
        let name = filename.uppercased()
        guard name.range(of: "^[NS][0-9]{2}[EW][0-9]{3}\\.HGT$", options: .regularExpression) != nil else { return nil }
        let chars = Array(name)
        guard let lat = Int(String(chars[1...2])), let lon = Int(String(chars[4...6])) else { return nil }
        let p = GeoPoint(Double(chars[0] == "S" ? -lat : lat), Double(chars[3] == "W" ? -lon : lon))
        return p.valid && p.latitude < 90 && p.longitude < 180 ? p : nil
    }
    public static func filename(at point: GeoPoint) -> String? {
        guard point.valid, point.latitude < 90, point.longitude < 180 else { return nil }
        let lat = Int(floor(point.latitude)), lon = Int(floor(point.longitude))
        return String(format: "%@%02d%@%03d.hgt", lat < 0 ? "S" : "N", abs(lat), lon < 0 ? "W" : "E", abs(lon))
    }
    public static func elevation(data: Data, origin: GeoPoint, point: GeoPoint) -> Double? {
        guard let n = dimension(bytes: data.count), point.valid,
              (origin.latitude...origin.latitude+1).contains(point.latitude),
              (origin.longitude...origin.longitude+1).contains(point.longitude) else { return nil }
        let x = (point.longitude-origin.longitude)*Double(n-1)
        let y = (origin.latitude+1-point.latitude)*Double(n-1)
        let x0 = min(n-2, Int(floor(x))), y0 = min(n-2, Int(floor(y)))
        let fx = x-Double(x0), fy = y-Double(y0)
        func sample(_ row: Int, _ column: Int) -> Double? {
            let i = (row*n+column)*2
            let value = Int16(bitPattern: UInt16(data[data.startIndex+i]) << 8 | UInt16(data[data.startIndex+i+1]))
            return value == Int16.min ? nil : Double(value)
        }
        guard let a = sample(y0,x0), let b = sample(y0,x0+1),
              let c = sample(y0+1,x0), let d = sample(y0+1,x0+1) else { return nil }
        return (a*(1-fx)+b*fx)*(1-fy)+(c*(1-fx)+d*fx)*fy
    }
}
