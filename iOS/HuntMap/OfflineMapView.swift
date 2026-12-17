import SwiftUI
import MapLibre
import HuntCore

/// MapLibre receives only a locally generated, source-free style and file-backed MBTiles.
/// No HTTP style, glyph, sprite or tile endpoint is configured by this view.
struct OfflineMapView: UIViewRepresentable {
    @AppStorage("hunt.map.style") private var storedMapStyle = MapBasemap.protomaps.rawValue
    private var mapStyle: String {
        let selected = MapBasemap(rawValue: storedMapStyle) ?? .outdoors
        return online && selected.requiresPRO && !allowsPremiumOnline ? MapBasemap.outdoors.rawValue : selected.rawValue
    }
    private var selectedStyle: URL {
        (MapBasemap(rawValue: mapStyle) ?? .outdoors).styleURL(apiKey: MapTilerConfiguration.apiKey) ?? MapBasemap.outdoors.styleURL(apiKey: "") ?? OfflineMapStyle.url
    }

    let zones: [GeoZone]
    var groundRevision: Int = 0
    let position: GeoPoint?
    let markers: [Marker]
    let track: Track?
    var navigationPath: [GeoPoint] = []
    var replayPosition: GeoPoint? = nil
    let tileFiles: [URL]
    let tileRevision: Int
    var offlineRoadLines: [OfflineRoadLine] = []
    var offlineRoadRevision = 0
    var routingGeneration = 0
    var nativeOfflineStyleURL: URL? = nil
    var protomapsOnlineStyleURL: URL? = nil
    var protomapsOfflineStyleURL: URL? = nil
    var protomapsHybridStyleURL: URL? = nil
    let online: Bool
    var allowsPremiumOnline = false
    @Binding var selectedZone: GeoZone?
    let weatherGrid: ForecastGrid?
    let weatherLayer: WeatherMapLayer
    var followsGPS = false
    var followPosition: GeoPoint? = nil
    var followFixTime: Date? = nil
    var navigationZoom: Double? = nil
    var courseUp = false
    var gpsCourse: Double? = nil
    var centerRequest: Int = 0
    var zoomCommand: Int = 0
    var overviewCommand: Int = 0
    var focusCoordinate: GeoPoint? = nil
    var highlightedGroundID: String? = nil
    var groundFitRequest: Int = 0
    var measurementPoints: [GeoPoint] = []
    var measurementClosed = false
    var measurementActive = false
    var onMapTap: (GeoPoint) -> Void = { _ in }
    var onMarkerTap: (UUID) -> Void = { _ in }
    var onViewportChanged: ([Double]) -> Void = { _ in }

    private var satelliteMode: Bool { [MapBasemap.satellite.rawValue, MapBasemap.hybrid.rawValue].contains(mapStyle) }
    private var resolvedStyleURL: URL {
        if online {
            return mapStyle == MapBasemap.protomaps.rawValue ? (protomapsOnlineStyleURL ?? selectedStyle) : selectedStyle
        }
        if mapStyle == MapBasemap.satellite.rawValue { return protomapsOfflineStyleURL ?? OfflineMapStyle.url }
        if mapStyle == MapBasemap.hybrid.rawValue && !tileFiles.isEmpty {
            return protomapsHybridStyleURL ?? protomapsOfflineStyleURL ?? OfflineMapStyle.url
        }
        return protomapsOfflineStyleURL ?? OfflineMapStyle.url
    }

    func makeCoordinator() -> Coordinator { Coordinator(selectedZone: $selectedZone) }

    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: .zero)
        container.clipsToBounds = true
        let styleURL = resolvedStyleURL
        let view = MLNMapView(frame: .zero, styleURL: styleURL)
        context.coordinator.requestedStyleURL = styleURL
        context.coordinator.fallbackStyleURL = protomapsOfflineStyleURL ?? OfflineMapStyle.url
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        view.showsScale = true
        view.scaleBarUsesMetricSystem = true
        view.scaleBarShouldShowDarkStyles = true
        view.scaleBarPosition = .bottomLeft
        view.scaleBarMargins = CGPoint(x: 16, y: 108)
        view.delegate = context.coordinator
        context.coordinator.zones = zones
        context.coordinator.onMapTap = onMapTap
        context.coordinator.measurementActive = measurementActive
        context.coordinator.updateMeasurement(view, points: measurementPoints, closed: measurementClosed)
        context.coordinator.onMarkerTap = onMarkerTap
        context.coordinator.onViewportChanged = onViewportChanged
        context.coordinator.isOffline = !online
        context.coordinator.hybridOffline = !online && satelliteMode
        context.coordinator.onlineSatellite = online && satelliteMode
        context.coordinator.satelliteHybrid = mapStyle == MapBasemap.hybrid.rawValue
        context.coordinator.routingGeneration = routingGeneration
        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.55
        longPress.cancelsTouchesInView = false
        longPress.delegate = context.coordinator
        view.addGestureRecognizer(longPress)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.require(toFail: longPress)
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        context.coordinator.map = view
        context.coordinator.fieldOverlay = WeatherFieldOverlay(mapView: view, hostView: container)
        context.coordinator.fieldOverlay?.configure(grid: weatherGrid, layer: weatherLayer)
        context.coordinator.windOverlay = WindParticlesOverlay(mapView: view, hostView: container)
        context.coordinator.windOverlay?.configure(grid: weatherGrid, enabled: weatherLayer == .wind)
        context.coordinator.groundLabels = GroundLabelsOverlay(mapView: view, hostView: container)
        context.coordinator.tilesReadyObserver = NotificationCenter.default.addObserver(
            forName: .huntMBTilesReady, object: nil, queue: .main
        ) { [weak coordinator = context.coordinator, weak view] _ in
            guard let coordinator, let view, let style = view.style else { return }
            coordinator.refreshOfflineTiles(style: style)
        }
        view.setCenter(CLLocationCoordinate2D(latitude: 43.24, longitude: 76.91), zoomLevel: 11, animated: false)
        context.coordinator.apply(view: view, files: tileFiles, revision: tileRevision)
        DispatchQueue.main.async { [weak coordinator = context.coordinator, weak view] in
            if let coordinator, let view { coordinator.reportViewport(in: view) }
        }
        return container
    }

    static func dismantleUIView(_ container: UIView, coordinator: Coordinator) {
        coordinator.windOverlay?.configure(grid: nil, enabled: false)
        coordinator.fieldOverlay?.configure(grid: nil, layer: .none)
        if let observer = coordinator.tilesReadyObserver { NotificationCenter.default.removeObserver(observer); coordinator.tilesReadyObserver = nil }
        coordinator.map?.delegate = nil
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard let view = context.coordinator.map else { return }
        let targetStyle = resolvedStyleURL
        context.coordinator.fallbackStyleURL = protomapsOfflineStyleURL ?? OfflineMapStyle.url
        // Update delegate state before a style change can trigger a callback.
        let needsRoadRefresh = context.coordinator.isOffline != !online ||
                               context.coordinator.routingGeneration != routingGeneration
        context.coordinator.isOffline = !online
        let nextHybrid = !online && satelliteMode
        let nextSatellite = online && satelliteMode
        let nextLabels = mapStyle == MapBasemap.hybrid.rawValue
        if context.coordinator.hybridOffline != nextHybrid || context.coordinator.onlineSatellite != nextSatellite || context.coordinator.satelliteHybrid != nextLabels {
            context.coordinator.onlineSatellite = nextSatellite
            context.coordinator.satelliteHybrid = nextLabels
            context.coordinator.hybridOffline = nextHybrid
            context.coordinator.invalidateRasterLayout()
        }
        context.coordinator.routingGeneration = routingGeneration
        if context.coordinator.requestedStyleURL != targetStyle {
            context.coordinator.requestedStyleURL = targetStyle
            view.styleURL = targetStyle
        }
        context.coordinator.zones = zones
        context.coordinator.onMapTap = onMapTap
        context.coordinator.measurementActive = measurementActive
        context.coordinator.updateMeasurement(view, points: measurementPoints, closed: measurementClosed)
        context.coordinator.onMarkerTap = onMarkerTap
        context.coordinator.onViewportChanged = onViewportChanged
        if needsRoadRefresh {
            DispatchQueue.main.async { [weak coordinator = context.coordinator, weak view] in
                if let coordinator, let view { coordinator.reportViewport(in: view) }
            }
        }
        context.coordinator.apply(view: view, files: tileFiles, revision: tileRevision)
        context.coordinator.fieldOverlay?.configure(grid: weatherGrid, layer: weatherLayer)
        context.coordinator.windOverlay?.configure(grid: weatherGrid, enabled: weatherLayer == .wind)
        // Diagnostic-only window geometry check. Read after UIKit finishes layout.
        DispatchQueue.main.async { [weak view] in
            guard let view, let window = view.window else { return }
            let mapFrame = view.convert(view.bounds, to: window)
            let windowFrame = window.bounds
            let matches = abs(mapFrame.minX - windowFrame.minX) <= 1 &&
                          abs(mapFrame.minY - windowFrame.minY) <= 1 &&
                          abs(mapFrame.width - windowFrame.width) <= 1 &&
                          abs(mapFrame.height - windowFrame.height) <= 1
            let geometry = "\(Int(mapFrame.minX)),\(Int(mapFrame.minY)),\(Int(mapFrame.width))x\(Int(mapFrame.height))"
            let defaults = UserDefaults.standard
            if defaults.string(forKey: "hunt.diag.mapFrame") != geometry || defaults.bool(forKey: "hunt.diag.fullscreenMap") != matches {
                defaults.set(geometry, forKey: "hunt.diag.mapFrame")
                defaults.set(matches, forKey: "hunt.diag.fullscreenMap")
            }
        }
        context.coordinator.highlightedGroundID = highlightedGroundID
        context.coordinator.updateAnnotations(view: view, zones: zones, groundRevision: groundRevision, markers: markers, position: position, track: track, navigationPath: navigationPath, replayPosition: replayPosition,
                                              weatherGrid: weatherGrid, weatherLayer: weatherLayer,
                                              offlineRoadLines: online ? [] : offlineRoadLines, offlineRoadRevision: offlineRoadRevision)
        context.coordinator.applyCameraCommands(view: view, position: focusCoordinate ?? position,
                                                centerRequest: centerRequest, zoomCommand: zoomCommand)
        context.coordinator.fitCountryIfNeeded(view: view, command: overviewCommand)
        context.coordinator.fitGroundIfNeeded(view: view, command: groundFitRequest, ground: zones.first(where: { $0.id == highlightedGroundID }))
        context.coordinator.followGPS(view: view, enabled: followsGPS, position: followPosition, fixTime: followFixTime, navigationZoom: navigationZoom)
        context.coordinator.applyCourse(view: view, enabled: courseUp && followsGPS, course: gpsCourse, fixTime: followFixTime)
    }

    final class Coordinator: NSObject, MLNMapViewDelegate, UIGestureRecognizerDelegate {
        var selectedZone: Binding<GeoZone?>
        var tilesReadyObserver: NSObjectProtocol?
        deinit {
            if let tilesReadyObserver { NotificationCenter.default.removeObserver(tilesReadyObserver) }
        }
        weak var map: MLNMapView?
        var requestedStyleURL: URL?
        var fallbackStyleURL: URL?
        var windOverlay: WindParticlesOverlay?
        var fieldOverlay: WeatherFieldOverlay?
        var groundLabels: GroundLabelsOverlay?
        var zones: [GeoZone] = []
        var measurementActive = false
        private var measurementAnnotations: [MLNAnnotation] = []
        private var lastMeasurementPoints: [GeoPoint] = []
        private var lastMeasurementClosed = false
        func updateMeasurement(_ view: MLNMapView, points: [GeoPoint], closed: Bool) {
            guard points != lastMeasurementPoints || closed != lastMeasurementClosed else { return }
            lastMeasurementPoints = points
            lastMeasurementClosed = closed
            if !measurementAnnotations.isEmpty { view.removeAnnotations(measurementAnnotations) }
            measurementAnnotations.removeAll()
            for (index, point) in points.enumerated() {
                let pin = MLNPointAnnotation()
                pin.coordinate = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
                pin.title = "MEASURE|\(index + 1)"
                measurementAnnotations.append(pin)
            }
            if points.count >= 2 {
                var coords = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                if closed && coords.count >= 3 {
                    let polygon = MLNPolygon(coordinates: &coords, count: UInt(coords.count))
                    polygon.title = "MEASURE_AREA"
                    measurementAnnotations.append(polygon)
                    coords.append(coords[0])
                }
                let line = MLNPolyline(coordinates: &coords, count: UInt(coords.count))
                line.title = "MEASURE_LINE"
                measurementAnnotations.append(line)
            }
            if !measurementAnnotations.isEmpty { view.addAnnotations(measurementAnnotations) }
        }
        var onMapTap: (GeoPoint) -> Void = { _ in }
        var onMarkerTap: (UUID) -> Void = { _ in }
        var onViewportChanged: ([Double]) -> Void = { _ in }
        var isOffline = false
        var hybridOffline = false
        var onlineSatellite = false
        var satelliteHybrid = false
        func invalidateRasterLayout() { lastRevision = -1 }
        var routingGeneration = 0
        private var markerAnnotations: [ObjectIdentifier: UUID] = [:]
        private var markerAppearance: [ObjectIdentifier: Marker] = [:]
        private var markerSignatures: [UUID: String] = [:]
        private var stableMarkers: [UUID: MLNPointAnnotation] = [:]
        private var gpsAnnotation: MLNPointAnnotation?
        private var roadAnnotations: [MLNAnnotation] = []
        private var trackAnnotations: [MLNAnnotation] = []
        private var routeAnnotations: [MLNAnnotation] = []
        private var replayAnnotation: MLNPointAnnotation?
        private var lastRoadRevision: Int?
        private var lastRoadCount: Int?
        private var lastTrackID: UUID?
        private var lastTrackFixes: [TrackFix] = []
        private var lastNavigationPath: [GeoPoint] = []
        private var lastMarkers: [Marker]?
        private var lastGroundRevision: Int?
        private var lastGroundCount: Int?
        private var lastHighlightedGroundID: String?
        private var groundAnnotations: [MLNAnnotation] = []
        private var groundKey = ""
        var highlightedGroundID: String?
        private var appliedGroundFitRequest = 0
        private func updateGroundAnnotations(_ view: MLNMapView, zones: [GeoZone], revision: Int) {
            guard revision != lastGroundRevision || zones.count != lastGroundCount || highlightedGroundID != lastHighlightedGroundID else { return }
            lastGroundRevision = revision
            lastGroundCount = zones.count
            lastHighlightedGroundID = highlightedGroundID
            var components: [String] = []
            components.reserveCapacity(zones.count + 1)
            for zone in zones {
                let revision: String = zone.attributes?["local_revision"] ?? ""
                let component = "\(zone.id):\(zone.name):\(revision)"
                components.append(component)
            }
            components.append(highlightedGroundID ?? "")
            components.append(String(revision))
            let key: String = components.joined(separator: "|")
            groundLabels?.configure(zones: zones, selectedID: highlightedGroundID, key: key)
            guard key != groundKey else { return }
            groundKey = key
            if !groundAnnotations.isEmpty { view.removeAnnotations(groundAnnotations) }
            groundAnnotations.removeAll()
            let ordered = zones.filter { $0.id != highlightedGroundID } + zones.filter { $0.id == highlightedGroundID }
            for zone in ordered {
                let selected = zone.id == highlightedGroundID
                for polygon in zone.polygons {
                    guard let outer = polygon.rings.first, outer.count >= 3 else { continue }
                    var coordinates = outer.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    let holes: [MLNPolygon] = polygon.rings.dropFirst().compactMap { ring in
                        guard ring.count >= 3 else { return nil }
                        var points = ring.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                        return MLNPolygon(coordinates: &points, count: UInt(points.count))
                    }
                    let shape = MLNPolygon(coordinates: &coordinates, count: UInt(coordinates.count), interiorPolygons: holes)
                    shape.title = selected ? "GROUND_SELECTED|" + zone.name : "GROUND|" + zone.name
                    groundAnnotations.append(shape)
                    for ring in polygon.rings where ring.count >= 3 {
                        var closed = ring
                        if closed.first != closed.last, let first = closed.first { closed.append(first) }
                        var border = closed.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                        let line = MLNPolyline(coordinates: &border, count: UInt(border.count))
                        line.title = selected ? "GROUND_SELECTED_BORDER" : "GROUND_BORDER"
                        groundAnnotations.append(line)
                    }
                }
            }
            if !groundAnnotations.isEmpty { view.addAnnotations(groundAnnotations) }
        }
        private var markerCoordinates: [(UUID, CLLocationCoordinate2D)] = []
        init(selectedZone: Binding<GeoZone?>) { self.selectedZone = selectedZone }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // MapLibre owns pan/pinch/double tap. Our single tap must not block them.
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Ignore taps on MapLibre controls; only canvas taps reach the handler.
            return touch.view is MLNMapView || touch.view?.isDescendant(of: map ?? UIView()) == true
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let map else { return }
            let coordinate = map.convert(recognizer.location(in: map), toCoordinateFrom: map)
            let point = GeoPoint(coordinate.latitude, coordinate.longitude)
            if point.valid { onMapTap(point) }
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, let map else { return }
            let screenPoint = recognizer.location(in: map)
            if measurementActive {
                let coordinate = map.convert(screenPoint, toCoordinateFrom: map)
                let point = GeoPoint(coordinate.latitude, coordinate.longitude)
                if point.valid { onMapTap(point) }
                return
            }
            // MapLibre can also dispatch didSelect for markers. Only handle it once.
            if let nearby = markerCoordinates.first(where: { _, coordinate in
                let markerPoint = map.convert(coordinate, toPointTo: map)
                return hypot(markerPoint.x - screenPoint.x, markerPoint.y - screenPoint.y) <= 28
            }) {
                onMarkerTap(nearby.0)
                return
            }
            let coordinate = map.convert(screenPoint, toCoordinateFrom: map)
            let point = GeoPoint(coordinate.latitude, coordinate.longitude)
            guard point.valid else { return }
            onMapTap(point)
        }

        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            // Selection is handled by hit testing in handleTap; prevent a duplicate sheet.
            mapView.deselectAnnotation(annotation, animated: false)
        }

        func mapView(_ mapView: MLNMapView, imageFor annotation: MLNAnnotation) -> MLNAnnotationImage? {
            if let pointAnnotation = annotation as? MLNPointAnnotation,
               let id = pointAnnotation.title,
               id.hasPrefix("MEASURE|") {
                if let cached = mapView.dequeueReusableAnnotationImage(withIdentifier: id) { return cached }
                let image = UIGraphicsImageRenderer(size: CGSize(width: 28, height: 28)).image { _ in
                    UIColor(red: 0.16, green: 0.85, blue: 0.40, alpha: 1).setFill()
                    UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 24, height: 24)).fill()
                    let label = String(id.split(separator: "|").last ?? "")
                    let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 11), .foregroundColor: UIColor.black]
                    let text = label as NSString
                    let size = text.size(withAttributes: attrs)
                    text.draw(at: CGPoint(x: (28-size.width)/2, y: (28-size.height)/2), withAttributes: attrs)
                }
                return MLNAnnotationImage(image: image, reuseIdentifier: id)
            }
            // GPS beacon only: saved markers retain their own icons and colors.
            if annotation.title == "GPS · текущая позиция" {
                let reuse = "hunt-gps-beacon-v1"
                if let cached = mapView.dequeueReusableAnnotationImage(withIdentifier: reuse) { return cached }
                let size = CGSize(width: 80, height: 80)
                let image = UIGraphicsImageRenderer(size: size).image { renderer in
                    let ctx = renderer.cgContext
                    let center = CGPoint(x: 40, y: 40)
                    let green = UIColor(red: 0.18, green: 0.98, blue: 0.40, alpha: 1)
                    for (radius, opacity) in [(CGFloat(37), CGFloat(0.07)), (28, 0.12), (19, 0.20), (11, 0.60)] {
                        let circle = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                        ctx.setFillColor(green.withAlphaComponent(opacity).cgColor)
                        ctx.fillEllipse(in: circle)
                        ctx.setStrokeColor(green.withAlphaComponent(opacity * 0.85).cgColor)
                        ctx.setLineWidth(1)
                        ctx.strokeEllipse(in: circle)
                    }
                    ctx.saveGState()
                    ctx.setShadow(offset: .zero, blur: 6, color: green.cgColor)
                    ctx.setFillColor(UIColor.white.cgColor)
                    ctx.fillEllipse(in: CGRect(x: 34, y: 34, width: 12, height: 12))
                    ctx.restoreGState()
                }
                return MLNAnnotationImage(image: image, reuseIdentifier: reuse)
            }
            guard let marker = markerAppearance[ObjectIdentifier(annotation as AnyObject)] else { return nil }
            let symbol = marker.symbol ?? MarkerStyle.defaultSymbol(for: marker.kind)
            let color = UIColor(hex: marker.colorHex ?? "#24DA66")
            let size = CGSize(width: 52, height: 52)
            let image = UIGraphicsImageRenderer(size: size).image { _ in
                let background = CGRect(x: 4, y: 4, width: 44, height: 44)
                color.setFill()
                UIBezierPath(roundedRect: background, cornerRadius: 13).fill()
                UIColor.white.withAlphaComponent(0.65).setStroke()
                let border = UIBezierPath(roundedRect: background.insetBy(dx: 1, dy: 1), cornerRadius: 12)
                border.lineWidth = 1.5
                border.stroke()
                let glyph = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold))
                    ?? UIImage(systemName: "mappin")
                glyph?.withTintColor(.white, renderingMode: .alwaysOriginal)
                    .draw(in: CGRect(x: 13, y: 13, width: 26, height: 26))
            }
            return MLNAnnotationImage(image: image, reuseIdentifier: "hunt-marker-\(marker.id.uuidString)-\(symbol)-\(marker.colorHex ?? "green")")
        }

        private var lastRevision = -1
        private var lastStyle: MLNStyle?
        private var latestFiles: [URL] = []
        private var centeredOnGPS = false
        private var lastFollowPoint: GeoPoint?
        private var lastNavigationZoom: Double?
        private var followingGPS = false
        private var courseWasEnabled = false
        private var followValidUntil = Date.distantPast
        private var recentering = false
        private var appliedCenterRequest = 0
        private var appliedZoomCommand = 0
        private var appliedOverviewCommand = 0
        func fitGroundIfNeeded(view: MLNMapView, command: Int, ground: GeoZone?) {
            guard command != appliedGroundFitRequest, let ground,
                  view.bounds.width > 1, view.bounds.height > 1 else { return }
            let points = ground.polygons.flatMap { $0.rings.first ?? [] }
            guard let south = points.map(\.latitude).min(), let north = points.map(\.latitude).max(),
                  let west = points.map(\.longitude).min(), let east = points.map(\.longitude).max(),
                  north > south, east > west else { return }
            appliedGroundFitRequest = command
            let bounds = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: south, longitude: west),
                                              ne: CLLocationCoordinate2D(latitude: north, longitude: east))
            view.setVisibleCoordinateBounds(bounds, edgePadding: UIEdgeInsets(top: 100, left: 35, bottom: 180, right: 75), animated: true)
        }

        func fitCountryIfNeeded(view: MLNMapView, command: Int) {
            guard command != appliedOverviewCommand else { return }
            appliedOverviewCommand = command
            view.setCenter(CLLocationCoordinate2D(latitude: 48.6, longitude: 67.0),
                           zoomLevel: 3.25, animated: true)
        }

        func followGPS(view: MLNMapView, enabled: Bool, position: GeoPoint?, fixTime: Date?, navigationZoom: Double? = nil) {
            guard enabled, let position, position.valid, let fixTime,
                  Date().timeIntervalSince(fixTime) >= -5, Date().timeIntervalSince(fixTime) < 30 else {
                followingGPS = false
                lastFollowPoint = nil
                lastNavigationZoom = nil
                followValidUntil = .distantPast
                return
            }
            let initial = !followingGPS
            followingGPS = true
            followValidUntil = fixTime.addingTimeInterval(30)
            let zoomChanged = navigationZoom != lastNavigationZoom
            guard initial || lastFollowPoint != position || zoomChanged else { return }
            lastFollowPoint = position
            lastNavigationZoom = navigationZoom
            let center = CLLocationCoordinate2D(latitude: position.latitude, longitude: position.longitude)
            view.setCenter(center, zoomLevel: (initial || zoomChanged) ? (navigationZoom ?? max(14, view.zoomLevel)) : view.zoomLevel, animated: !initial && !UIAccessibility.isReduceMotionEnabled)
        }

        func applyCourse(view: MLNMapView, enabled: Bool, course: Double?, fixTime: Date?) {
            let animated = !UIAccessibility.isReduceMotionEnabled
            if !enabled {
                if courseWasEnabled { view.setDirection(0, animated: animated) }
                courseWasEnabled = false
                return
            }
            courseWasEnabled = true
            guard let course, course.isFinite, course >= 0, course < 360,
                  let fixTime, Date().timeIntervalSince(fixTime) >= -5,
                  Date().timeIntervalSince(fixTime) < 30 else { return }
            let delta = abs((course - view.direction + 540).truncatingRemainder(dividingBy: 360) - 180)
            guard delta >= 5 else { return }
            view.setDirection(course, animated: animated)
        }

        func applyCameraCommands(view: MLNMapView, position: GeoPoint?, centerRequest: Int, zoomCommand: Int) {
            if centerRequest != appliedCenterRequest, let position {
                view.setCenter(CLLocationCoordinate2D(latitude: position.latitude, longitude: position.longitude),
                               zoomLevel: max(view.zoomLevel, 13), animated: true)
                appliedCenterRequest = centerRequest
            }
            if zoomCommand != appliedZoomCommand {
                let delta = zoomCommand - appliedZoomCommand
                let nextZoom = max(2, min(20, view.zoomLevel + Double(delta)))
                view.setZoomLevel(nextZoom, animated: true)
                appliedZoomCommand = zoomCommand
            }
        }

        func apply(view: MLNMapView, files: [URL], revision: Int) {
            let changedFiles = latestFiles != files
            latestFiles = files
            if changedFiles || revision != lastRevision || lastStyle !== view.style {
                lastRevision = revision
                if let style = view.style { configure(style: style, files: files); lastStyle = style }
            }
        }

        func mapView(_ mapView: MLNMapView, didFailLoadingMapWithError error: Error) {
            AppDiagnosticLog.shared.recordError(subsystem: "Карта",
                operation: "MapLibre загрузка стиля или карты", error: error)
            if let fallback = fallbackStyleURL, mapView.styleURL != fallback {
                // Preserve offline map if external vector style failed; do not retry in a loop.
                mapView.styleURL = fallback
            }
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            configure(style: style, files: latestFiles)
            lastStyle = style
            fieldOverlay?.setNeedsDisplay()
            windOverlay?.setNeedsDisplay()
            groundLabels?.cameraChanged(force: true)
        }

        func refreshOfflineTiles(style: MLNStyle) {
            configure(style: style, files: latestFiles)
        }

        private func configure(style: MLNStyle, files: [URL]) {
            // Localize visible vector labels on every style load or style change.
            // Source data can omit name:ru; retain its original value rather than hide it.
            RussianMapLabels.apply(to: style)
            // Remove only layers created here; preserve any other application layers.
            for layer in style.layers where layer.identifier.hasPrefix("hunt-raster-") {
                let id = layer.identifier
                style.removeLayer(layer)
                if let source = style.source(withIdentifier: id) { style.removeSource(source) }
            }
            let remoteID = "qaz-online-satellite"
            if let layer = style.layer(withIdentifier: remoteID) { style.removeLayer(layer) }
            if let source = style.source(withIdentifier: remoteID) { style.removeSource(source) }
            if onlineSatellite {
                let source = MLNRasterTileSource(identifier: remoteID, tileURLTemplates: ["https://qaztrail.kz/v1/web/satellite/{z}/{x}/{y}?render=2&imagery=2025q3c"], options: [.minimumZoomLevel: 8, .maximumZoomLevel: 13, .tileSize: 256])
                style.addSource(source)
                let layer = MLNRasterStyleLayer(identifier: remoteID, source: source)
                if satelliteHybrid, let anchor = style.layers.first(where: { $0 is MLNLineStyleLayer || $0 is MLNSymbolStyleLayer }) { style.insertLayer(layer, below: anchor) }
                else { style.addLayer(layer) }
                return
            }
            // Hybrid only: use local MBTiles below Protomaps road/trail labels.
            let hasProtomaps = style.source(withIdentifier: "protomaps_0") != nil
            if hasProtomaps && !hybridOffline { return }
            // Raster MBTiles are served by the existing loopback-only tile service.
            // MapLibre cannot open arbitrary mbtiles:// files using a generic HTTP source.
            let server = LocalMBTilesServer.shared
            let registered = server.register(files)
            for (index, entry) in registered.enumerated() {
                let (key, _) = entry
                guard let template = server.tileTemplate(for: key) else { continue }
                let id = "hunt-raster-\(index)"
                let source = hybridOffline ? MLNRasterTileSource(identifier: id, tileURLTemplates: [template], options: [.minimumZoomLevel: 8, .maximumZoomLevel: 13, .tileSize: 256]) : MLNRasterTileSource(identifier: id, tileURLTemplates: [template])
                style.addSource(source)
                let raster = MLNRasterStyleLayer(identifier: id, source: source)
                if hasProtomaps && hybridOffline,
                   let vector = style.layer(withIdentifier: "highways_0") {
                    style.insertLayer(raster, below: vector)
                } else {
                    style.addLayer(raster)
                }
            }
        }

        func mapViewRegionIsChanging(_ mapView: MLNMapView) {
            groundLabels?.cameraChanged()
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            groundLabels?.cameraChanged(force: true)
            fieldOverlay?.setNeedsDisplay()
            reportViewport(in: mapView)
            restoreFollowCenterIfNeeded(mapView)
        }

        private func restoreFollowCenterIfNeeded(_ view: MLNMapView) {
            guard followingGPS, !recentering, Date() <= followValidUntil, let point = lastFollowPoint,
                  view.bounds.width > 1, view.bounds.height > 1 else { return }
            let target = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
            let pixel = view.convert(target, toPointTo: view)
            guard hypot(pixel.x - view.bounds.midX, pixel.y - view.bounds.midY) > 16 else { return }
            recentering = true
            view.setCenter(target, zoomLevel: view.zoomLevel, animated: false)
            recentering = false
        }

        func reportViewport(in view: MLNMapView) {
            let area = view.visibleCoordinateBounds
            let bounds = [min(area.sw.longitude, area.ne.longitude),
                          min(area.sw.latitude, area.ne.latitude),
                          max(area.sw.longitude, area.ne.longitude),
                          max(area.sw.latitude, area.ne.latitude)]
            guard bounds.allSatisfy({ $0.isFinite }) else { return }
            onViewportChanged(bounds)
        }

        func updateAnnotations(view: MLNMapView, zones: [GeoZone], groundRevision: Int, markers: [Marker], position: GeoPoint?, track: Track?, navigationPath: [GeoPoint], replayPosition: GeoPoint?,
                               weatherGrid: ForecastGrid?, weatherLayer: WeatherMapLayer,
                               offlineRoadLines: [OfflineRoadLine], offlineRoadRevision: Int) {
            // Persistent MLNPointAnnotation identity is critical for tapping. Recreating
            // every marker on each GPS/SwiftUI update used to cancel selection gestures.
            updateGroundAnnotations(view, zones: zones, revision: groundRevision)
            if lastRoadRevision != offlineRoadRevision || lastRoadCount != offlineRoadLines.count {
                lastRoadRevision = offlineRoadRevision
                lastRoadCount = offlineRoadLines.count
                if !roadAnnotations.isEmpty { view.removeAnnotations(roadAnnotations) }
                roadAnnotations = offlineRoadLines.compactMap { road in
                    guard road.points.count >= 2 else { return nil }
                    var coordinates = road.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    let line = MLNPolyline(coordinates: &coordinates, count: UInt(coordinates.count))
                    line.title = road.isTrail ? "OFFLINE|TRAIL" : "OFFLINE|ROAD"
                    return line
                }
                if !roadAnnotations.isEmpty { view.addAnnotations(roadAnnotations) }
            }
            let fixes = track?.fixes ?? []
            if lastTrackID != track?.id || lastTrackFixes != fixes {
                lastTrackID = track?.id
                lastTrackFixes = fixes
                if !trackAnnotations.isEmpty { view.removeAnnotations(trackAnnotations) }
                trackAnnotations = []
                var segment: [GeoPoint] = []
                func finishSegment() {
                    guard segment.count >= 2 else { segment.removeAll(keepingCapacity: true); return }
                    // Rendering only: full-resolution fixes remain untouched.
                    let visible = TrackRendering.simplified(segment, toleranceMeters: 2, maxPoints: 4000)
                    var coordinates = visible.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    let line = MLNPolyline(coordinates: &coordinates, count: UInt(coordinates.count))
                    line.title = "Записанный маршрут"
                    trackAnnotations.append(line)
                    segment.removeAll(keepingCapacity: true)
                }
                for (index, fix) in fixes.enumerated() {
                    if index > 0 {
                        let dt = fix.timestamp.timeIntervalSince(fixes[index - 1].timestamp)
                        if fix.segmentStart == true || dt > 120 || dt <= 0 { finishSegment() }
                    }
                    if fix.point.valid { segment.append(fix.point) } else { finishSegment() }
                }
                finishSegment()
                if !trackAnnotations.isEmpty { view.addAnnotations(trackAnnotations) }
            }
            if lastNavigationPath != navigationPath {
                lastNavigationPath = navigationPath
                if !routeAnnotations.isEmpty { view.removeAnnotations(routeAnnotations) }
                routeAnnotations = []
                if navigationPath.count >= 2 {
                    var coords = navigationPath.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    let route = MLNPolyline(coordinates: &coords, count: UInt(coords.count))
                    route.title = "NAV|HUNT"
                    routeAnnotations = [route]
                    view.addAnnotations(routeAnnotations)
                }
            }
            if let replayPosition, replayPosition.valid {
                let coordinate = CLLocationCoordinate2D(latitude: replayPosition.latitude, longitude: replayPosition.longitude)
                if let pin = replayAnnotation {
                    if pin.coordinate.latitude != coordinate.latitude || pin.coordinate.longitude != coordinate.longitude { pin.coordinate = coordinate }
                } else {
                    let pin = MLNPointAnnotation()
                    pin.coordinate = coordinate
                    pin.title = "REPLAY|LOCATION"
                    replayAnnotation = pin
                    view.addAnnotation(pin)
                }
            } else if let pin = replayAnnotation {
                view.removeAnnotation(pin)
                replayAnnotation = nil
            }
            if lastMarkers != markers {
                lastMarkers = markers
            let incoming = Set(markers.map(\.id))
            for (id, annotation) in stableMarkers where !incoming.contains(id) {
                view.removeAnnotation(annotation)
                stableMarkers.removeValue(forKey: id)
                markerAnnotations.removeValue(forKey: ObjectIdentifier(annotation))
                markerAppearance.removeValue(forKey: ObjectIdentifier(annotation))
                markerSignatures.removeValue(forKey: id)
            }
            markerCoordinates.removeAll(keepingCapacity: true)
            for marker in markers where marker.coordinate.valid {
                let signature = "\(marker.title)|\(marker.kind)|\(marker.symbol ?? "")|\(marker.colorHex ?? "")|\(marker.coordinate.latitude)|\(marker.coordinate.longitude)"
                let annotation: MLNPointAnnotation
                if let existing = stableMarkers[marker.id], markerSignatures[marker.id] == signature {
                    annotation = existing
                } else {
                    if let existing = stableMarkers.removeValue(forKey: marker.id) {
                        view.removeAnnotation(existing)
                        markerAnnotations.removeValue(forKey: ObjectIdentifier(existing))
                        markerAppearance.removeValue(forKey: ObjectIdentifier(existing))
                    }
                    let fresh = MLNPointAnnotation()
                    fresh.coordinate = CLLocationCoordinate2D(latitude: marker.coordinate.latitude, longitude: marker.coordinate.longitude)
                    fresh.title = marker.title
                    annotation = fresh
                    stableMarkers[marker.id] = fresh
                    // Register appearance BEFORE addAnnotation so delegate imageFor receives it.
                    markerAnnotations[ObjectIdentifier(fresh)] = marker.id
                    markerAppearance[ObjectIdentifier(fresh)] = marker
                    view.addAnnotation(fresh)
                    markerSignatures[marker.id] = signature
                }
                markerCoordinates.append((marker.id, annotation.coordinate))
            }
            }
            // Keep GPS independent from editable markers (never assign a marker UUID).
            if let position, position.valid {
                let coordinate = CLLocationCoordinate2D(latitude: position.latitude, longitude: position.longitude)
                if let gps = gpsAnnotation {
                    if gps.coordinate.latitude != coordinate.latitude || gps.coordinate.longitude != coordinate.longitude { gps.coordinate = coordinate }
                } else {
                    let gps = MLNPointAnnotation()
                    gps.title = "GPS · текущая позиция"
                    gps.coordinate = coordinate
                    gpsAnnotation = gps
                    view.addAnnotation(gps)
                }
                if !centeredOnGPS { view.setCenter(coordinate, animated: false); centeredOnGPS = true }
            } else if let gpsAnnotation {
                view.removeAnnotation(gpsAnnotation)
                self.gpsAnnotation = nil
            }
        }

        func mapView(_ mapView: MLNMapView, alphaForShapeAnnotation annotation: MLNShape) -> CGFloat {
            if annotation.title == "MEASURE_AREA" { return 0.18 }
            if annotation.title?.hasPrefix("GROUND_SELECTED|") == true { return 0.46 }
            if annotation.title?.hasPrefix("GROUND|") == true { return 0.25 }
            if annotation.title == "GROUND_BORDER" || annotation.title == "GROUND_SELECTED_BORDER" { return 1 }
            return annotation.title?.hasPrefix("WX|") == true ? 0.40 : 0.95
        }
        func mapView(_ mapView: MLNMapView, fillColorForPolygonAnnotation annotation: MLNPolygon) -> UIColor {
            if annotation.title == "MEASURE_AREA" { return .systemGreen }
            if annotation.title?.hasPrefix("GROUND_SELECTED|") == true { return UIColor(red: 0.18, green: 1, blue: 0.26, alpha: 1) }
            if annotation.title?.hasPrefix("GROUND|") == true { return .systemGreen }
            guard let title = annotation.title, title.hasPrefix("WX|") else { return .clear }
            let fields = title.split(separator: "|", omittingEmptySubsequences: false)
            guard fields.count == 3, let value = Double(fields[2]) else { return .clear }
            switch String(fields[1]) {
            case "Ветер":
                return value < 15 ? .systemTeal : (value < 35 ? .systemYellow : .systemRed)
            case "Давление":
                return value < 1000 ? .systemBlue : (value < 1020 ? .systemGreen : .systemOrange)
            case "Осадки":
                return value < 0.1 ? .clear : (value < 2 ? .systemBlue : (value < 8 ? .systemPurple : .systemRed))
            default: return .clear
            }
        }
        func mapView(_ mapView: MLNMapView, strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor {
            if annotation.title == "MEASURE_LINE" || annotation.title == "MEASURE_AREA" { return .white }
            if annotation.title == "GROUND_SELECTED_BORDER" || annotation.title?.hasPrefix("GROUND_SELECTED|") == true { return UIColor(red: 0.48, green: 1, blue: 0.36, alpha: 1) }
            if annotation.title == "GROUND_BORDER" || annotation.title?.hasPrefix("GROUND|") == true { return UIColor(red: 0.12, green: 0.89, blue: 0.22, alpha: 1) }
            if annotation.title?.hasPrefix("WX-ISOBAR|") == true { return .white }
            if annotation.title?.hasPrefix("WX-WIND|") == true { return .white }
            if annotation.title == "OFFLINE|TRAIL" { return .systemOrange }
            if annotation.title == "OFFLINE|ROAD" { return .systemGreen }
            if annotation.title == "NAV|HUNT" { return .systemCyan }
            if annotation.title == "Записанный маршрут" { return .systemGreen }
            return annotation.title?.hasPrefix("НЕ ПРОВЕРЕНО") == true ? .systemYellow : .systemOrange
        }
        func mapView(_ mapView: MLNMapView, lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat {
            if annotation.title == "MEASURE_LINE" { return 2 }
            if annotation.title == "GROUND_SELECTED_BORDER" { return 6 }
            if annotation.title == "GROUND_BORDER" { return 3.5 }
            if annotation.title?.hasPrefix("WX-ISOBAR|") == true { return 1.8 }
            if annotation.title?.hasPrefix("WX-WIND|") == true { return 2.3 }
            if annotation.title == "OFFLINE|TRAIL" { return 2.5 }
            if annotation.title == "OFFLINE|ROAD" { return 2 }
            if annotation.title == "NAV|HUNT" { return 5 }
            return annotation.title == "Записанный маршрут" ? 4 : 3
        }
    }
}

private enum OfflineMapStyle {
    static let url: URL = {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("hunt-map-offline-v1.style.json")
        // Explicitly empty sources means rendering a blank map when no offline package is present.
        // Never substitute an internet basemap.
        let json = """
        {"version":8,"name":"QAZ TRAIL strict offline","sources":{},"layers":[{"id":"background","type":"background","paint":{"background-color":"#102332"}}]}
        """
        do { try Data(json.utf8).write(to: destination, options: [.atomic]) }
        catch { assertionFailure("Could not create offline style: \(error)") }
        return destination
    }()
}

/// MapLibre's style labels must be localized separately from the iOS interface.
/// A satellite raster may contain burned-in text that cannot be rewritten.
private enum RussianMapLabels {
    static func apply(to style: MLNStyle) {
        for case let symbol as MLNSymbolStyleLayer in style.layers {
            // Do not replace motorway numbers, route shields or other symbol-only layers.
            let identifier = symbol.identifier.lowercased()
            guard identifier.contains("label") || identifier.contains("name") ||
                  identifier.contains("place") || identifier.contains("country") ||
                  identifier.contains("settlement") || identifier.contains("road") ||
                  identifier.contains("street") || identifier.contains("poi") else { continue }
            guard symbol.text != nil else { continue }
            symbol.text = NSExpression(
                format: "mgl_coalesce({%K, %K, %K})",
                "name:ru", "name", "name:en"
            )
        }
    }
}