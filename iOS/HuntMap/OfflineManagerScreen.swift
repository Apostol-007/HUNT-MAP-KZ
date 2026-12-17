import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import CoreLocation
import HuntCore

struct OfflineManagerScreen: View {
    @ObservedObject var hosting: HostingOfflineDownloads
    @ObservedObject private var subscription = SubscriptionStore.shared
    @State private var showSubscription = false
    @ObservedObject var tiles: OfflineTileStore
    @ObservedObject var protomaps: ProtomapsOfflineStore
    @ObservedObject var valhalla: ValhallaRoutingStore
    let startupBusy: Bool
    var onCancelStartup: () -> Void = {}
    var addressControls: AnyView? = nil
    var onAddressAppear: () async -> Void = {}
    var addressReady = false
    var groundCount = 0
    var currentPosition: GeoPoint? = nil
    @State private var importingSatellite = false
    @State private var importingDEM = false
    @State private var terrainStatus = "Не проверено"
    @State private var integrityStatus = "Не проверено"
    @State private var integrityTask: Task<Void, Never>?
    @State private var russianVoice = false
    @State private var gpsAllowed = false
    @AppStorage("hunt.network.strictOffline") private var strictNetworkOffline = false
    @Environment(\.dismiss) private var dismiss
    @State private var filter: Filter = .all
    @State private var query = ""
    @State private var catalogAddress = ""
    @State private var freeBytes: Int64?
    @State private var showPackages = false
    @State private var packageKind: PackageKind = .vector
    private enum PackageKind: String, CaseIterable { case vector = "PMTiles", raster = "MBTiles", satellite = "Спутник", roads = "Дороги", navigation = "Valhalla" }
    @State private var job: Task<Void, Never>?
    @State private var deletePack: ProtomapsPack?
    private enum Filter: String, CaseIterable { case all = "Все", installed = "Установлено", missing = "Доступно" }
    private var locked: Bool { startupBusy || job != nil || hosting.busy || protomaps.busy || tiles.busy }
    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
    private func matches(_ name: String, installed: Bool) -> Bool {
        (query.isEmpty || name.localizedCaseInsensitiveContains(query)) &&
        (filter == .all || (filter == .installed && installed) || (filter == .missing && !installed))
    }
    private func startPremium(_ operation: @escaping @MainActor () async -> Void) {
        guard subscription.hasPro else { showSubscription = true; return }
        start(operation)
    }
    private func start(_ operation: @escaping @MainActor () async -> Void) {
        guard !locked, !strictNetworkOffline else { return }
        job = Task { @MainActor in
            await operation()
            job = nil
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    summary
                    if !subscription.hasPro {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Новые карты · PRO").font(.headline)
                            Text("Сохранённые карты и импорт собственных файлов доступны. Для новых пакетов QAZ TRAIL нужна подписка.").font(.caption)
                            HuntAction(title: "Посмотреть подписку", symbol: "lock.open") { showSubscription = true }
                        }.huntSurface()
                    }
                    readiness
                    terrainControls
                    if let addressControls { addressControls.huntSurface() }
                    controls
                    if hosting.busy || protomaps.busy || tiles.busy || job != nil { progress }
                    if showPackages {
                        Picker("Тип пакета", selection: $packageKind) {
                            ForEach(PackageKind.allCases, id: \.self) { kind in Text(kind.rawValue).tag(kind) }
                        }.pickerStyle(.segmented)
                        switch packageKind {
                        case .vector: vectorSection
                        case .raster: rasterSection
                        case .satellite: satelliteSection
                        case .roads: roadsSection
                        case .navigation: navigationSection
                        }
                    } else {
                        ProgressView("Подготовка списка…").font(.caption)
                    }
                }.padding(.horizontal, 18).padding(.vertical, 14)
            }.background(HuntReference.background.ignoresSafeArea())
            .navigationTitle("Офлайн-карты")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Button("Готово") { dismiss() }.accessibilityIdentifier("offline_manager_close")
            } }
            .confirmationDialog("Удалить векторный пакет?", isPresented: Binding(
                get: { deletePack != nil }, set: { if !$0 { deletePack = nil } })) {
                Button("Удалить", role: .destructive) {
                    if let item = deletePack { protomaps.delete(item) }
                    deletePack = nil
                }.disabled(locked || strictNetworkOffline)
                Button("Отмена", role: .cancel) { deletePack = nil }
            } message: { Text("Удаляется только выбранный PMTiles. Маршруты и метки сохраняются.") }
        }
        .sheet(isPresented: $showSubscription) { SubscriptionScreen().huntModal() }
        .fileImporter(isPresented: $importingSatellite, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await tiles.importLocal(url, satellite: true) }
            } else if case .failure(let error) = result { terrainStatus = error.localizedDescription }
        }
        .fileImporter(isPresented: $importingDEM, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task {
                    do { try await LocalTerrainStore.shared.install(url); await refreshTerrain() }
                    catch { terrainStatus = error.localizedDescription }
                }
            } else if case .failure(let error) = result { terrainStatus = error.localizedDescription }
        }
        .onDisappear { integrityTask?.cancel() }
        .interactiveDismissDisabled(job != nil)
        .onAppear { catalogAddress = protomaps.catalogAddress; HuntPerformance.shared.markOfflineOpened() }
        .task {
            // Let the sheet present before constructing any catalogue rows.
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard !Task.isCancelled else { return }
            showPackages = true
            await onAddressAppear()
            russianVoice = AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix("ru") }
            let authorization = CLLocationManager().authorizationStatus
            gpsAllowed = authorization == .authorizedAlways || authorization == .authorizedWhenInUse
            await refreshTerrain()
            let free = await Task.detached(priority: .utility) {
                let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                return try? folder?.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            }.value
            guard !Task.isCancelled else { return }
            freeBytes = free
        }
    }
    private var readiness: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Строгий офлайн-режим", isOn: $strictNetworkOffline)
            Text("Проверка перед выездом").font(.headline)
            readinessRow("Карты", ready: !protomaps.installed.isEmpty || !tiles.installed.isEmpty)
            readinessRow("Спутниковые MBTiles", ready: !tiles.satellitePaths.isEmpty)
            readinessRow("Разрешение GPS", ready: gpsAllowed)
            readinessRow("Русский голос в списке iOS", ready: russianVoice)
            Text("Отклонено запросов: \(HuntNetworkPolicy.blockedRequests) · отменено сессий: \(HuntNetworkPolicy.cancelledSessions)").font(.caption)
            readinessRow("Адресная база", ready: addressReady)
            readinessRow("Valhalla", ready: valhalla.tilesInstalled)
            readinessRow("Границы угодий", ready: groundCount > 0)
            if let point = currentPosition {
                let covered = protomaps.installed.contains { item in
                    let b = item.bounds
                    return b.count == 4 && b[0] <= point.longitude && point.longitude <= b[2] && b[1] <= point.latitude && point.latitude <= b[3]
                }
                readinessRow("Текущая точка в bbox PMTiles", ready: covered)
            }
            Text("Наличие файлов и bbox не гарантируют покрытие тайлами. Проверьте район и маршрут без сети.").font(.caption)
            Button(integrityTask == nil ? "Проверить SHA-256 карт" : "Отменить проверку") {
                if let integrityTask { integrityTask.cancel() }
                else { verifyInstalledMaps() }
            }
            Text(integrityStatus).font(.caption)
            if strictNetworkOffline { Text("Для загрузки пакетов выключите строгий режим.").font(.caption) }
        }.huntSurface()
    }

    private var terrainControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Спутник и рельеф").font(.headline)
            Text("Импортируйте только снимки с разрешением на локальное хранение. Тип спутникового файла подтверждает пользователь.").font(.caption)
            Button("Спутниковый каталог QAZ TRAIL") {
                packageKind = .satellite
                start { await tiles.refreshSatellite() }
            }.disabled(locked || strictNetworkOffline)
            Button("Импорт спутникового MBTiles") { importingSatellite = true }.disabled(tiles.busy)
            Text(tiles.message).font(.caption)
            Button("Импорт DEM SRTM (.hgt)") { importingDEM = true }
            Text(terrainStatus).font(.caption)
            Button("Проверить высоту в текущей точке") { Task { await refreshTerrain() } }
            Text("HGT: высоты EGM96 для SRTM; не смешиваются с GPS-высотой.").font(.caption)
        }.huntSurface()
    }
    private func refreshTerrain() async {
        let count = await LocalTerrainStore.shared.tileCount()
        terrainStatus = "DEM: \(count) локальных клеток"
        if let point = currentPosition {
            do {
                if let elevation = try await LocalTerrainStore.shared.elevation(at: point) {
                    terrainStatus += " · высота SRTM: \(Int(elevation.rounded())) м"
                } else { terrainStatus += " · текущая точка вне данных или NoData" }
            } catch { terrainStatus += " · " + error.localizedDescription }
        }
    }

    private func verifyInstalledMaps() {
        let entries = protomaps.installed.map { (protomaps.file($0), $0.sha256) }
            + tiles.installed.map { (tiles.path(for: $0), $0.sha256) }
        guard !entries.isEmpty else { integrityStatus = "Нет установленных карт"; return }
        integrityTask = Task {
            defer { integrityTask = nil }
            var good = 0
            var bad = 0
            for (index, item) in entries.enumerated() {
                if Task.isCancelled { integrityStatus = "Проверка отменена"; return }
                integrityStatus = "Проверка \(index + 1)/\(entries.count)"
                do {
                    let digest = try await HuntBackgroundWork.digest(item.0)
                    if digest.lowercased() == item.1.lowercased() { good += 1 } else { bad += 1 }
                } catch is CancellationError { integrityStatus = "Проверка отменена"; return }
                catch { bad += 1 }
            }
            integrityStatus = "SHA-256: совпало \(good), ошибок \(bad). Файлы не удалены."
        }
    }

    private func readinessRow(_ title: String, ready: Bool) -> some View {
        Label(title + (ready ? " · есть локальные данные" : " · не установлено"), systemImage: ready ? "checkmark.circle" : "exclamationmark.circle")
            .font(.caption)
            .foregroundStyle(ready ? Color.green : Color.orange)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Установленные данные").font(.headline).accessibilityIdentifier("offline_manager_ready")
            HStack {
                count("PMTiles", protomaps.installed.count)
                Spacer()
                count("MBTiles", tiles.installed.count)
                Spacer()
                count("Дороги", hosting.installedRoutes.count)
            }
            if let free = freeBytes {
                Text("Свободно для загрузок: " + size(free)).font(.caption).foregroundStyle(HuntReference.muted)
            }
            Text("Установленные пакеты доступны без сети. Наличие пакета не гарантирует покрытие всей территории.")
                .font(.caption).foregroundStyle(HuntReference.muted)
        }.huntSurface()
    }
    private func count(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(value)).font(.title2.bold()).foregroundStyle(HuntReference.green)
            Text(label).font(.caption).foregroundStyle(HuntReference.muted)
        }
    }
    private var controls: some View {
        VStack(spacing: 10) {
            TextField("HTTPS-адрес каталога", text: $catalogAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.URL).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("protomaps_catalog_address")
            HuntAction(title: "Проверить хостинг и каталог", symbol: "link") {
                protomaps.setCatalogAddress(catalogAddress)
                start { await protomaps.refresh() }
            }.disabled(locked || catalogAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text(protomaps.diagnostic).font(.caption).foregroundStyle(HuntReference.muted)
            HuntSearchField(text: $query, placeholder: "Поиск пакетов")
            HStack(spacing: 8) {
                ForEach(Filter.allCases, id: \.self) { item in
                    Button { filter = item } label: {
                        Text(item.rawValue).font(.caption.bold()).frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(filter == item ? Color.black : HuntReference.green)
                            .background(filter == item ? HuntReference.green : HuntReference.card, in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                HuntAction(title: "Обновить каталог", symbol: "arrow.clockwise") {
                    start { await hosting.refresh(); if !Task.isCancelled { await protomaps.refresh() } }
                }.disabled(locked || strictNetworkOffline)
            }
            if startupBusy {
                Text("Синхронизация выполняется в фоне.").font(.caption).foregroundStyle(.orange)
                HuntAction(title: "Остановить синхронизацию", symbol: "stop.circle") { onCancelStartup() }
            }
        }
    }
    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            if hosting.busy {
                Text(hosting.activePack.isEmpty ? "Каталог карт" : hosting.activePack).font(.caption.bold())
                ProgressView(value: hosting.progress).tint(HuntReference.green)
                Text("Прогресс сборки проверенных частей пакета").font(.caption2)
            }
            if protomaps.busy {
                Text(protomaps.status).font(.caption)
                ProgressView(value: protomaps.progress).tint(HuntReference.green)
                Text("Прогресс проверки файла, не сетевой счётчик").font(.caption2)
            }
            if tiles.busy {
                Text(tiles.message).font(.caption)
                ProgressView(value: tiles.progress).tint(HuntReference.green)
            }
            if job != nil {
                HuntAction(title: "Прервать операцию", symbol: "stop.circle") { job?.cancel() }
            }
        }.huntSurface()
    }
    private var vectorSection: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            Text("Векторные карты · PMTiles").font(.headline)
            let availableIDs = Set(protomaps.available.map(\.id))
            let installedByID = Dictionary(protomaps.installed.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let items = protomaps.available + protomaps.installed.filter { !availableIDs.contains($0.id) }
            ForEach(items.filter { matches($0.name, installed: installedByID[$0.id] != nil) }) { item in
                let existing = installedByID[item.id]
                let current = existing?.sha256.lowercased() == item.sha256.lowercased()
                if matches(item.name, installed: existing != nil) {
                    VStack(alignment: .leading, spacing: 8) {
                        packageTitle(item.name, detail: size(item.bytes) + " · zoom \(item.minzoom)–\(item.maxzoom)", state: current ? "Установлено" : existing == nil ? "Доступно" : "Есть обновление")
                        if !current && availableIDs.contains(item.id) {
                            HuntAction(title: subscription.hasPro ? (existing == nil ? "Скачать" : "Обновить") : "Скачать / обновить · PRO", symbol: subscription.hasPro ? "arrow.down.circle" : "lock.fill") {
                                startPremium { await protomaps.downloadPack(id: item.id) }
                            }.disabled(locked || strictNetworkOffline)
                        }
                        if let existing {
                            Button("Удалить пакет", role: .destructive) { deletePack = existing }
                                .font(.caption).disabled(locked || strictNetworkOffline)
                        }
                    }.huntSurface()
                }
            }
            Text(protomaps.status).font(.caption).foregroundStyle(HuntReference.muted)
        }
    }
    private var rasterSection: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            Text("Растровые карты · MBTiles").font(.headline)
            let hashes = Set(tiles.installed.map { $0.sha256.lowercased() })
            ForEach(hosting.maps.filter { matches($0.name, installed: hashes.contains($0.sha256.lowercased())) }) { item in
                let installed = hashes.contains(item.sha256.lowercased())
                if matches(item.name, installed: installed) {
                    VStack(alignment: .leading, spacing: 8) {
                        packageTitle(item.name, detail: size(item.bytes), state: installed ? "Установлено" : "Доступно")
                        if !installed {
                            HuntAction(title: subscription.hasPro ? "Скачать" : "Скачать · PRO", symbol: subscription.hasPro ? "arrow.down.circle" : "lock.fill") {
                                startPremium { await hosting.installMap(item, tiles: tiles) }
                            }.disabled(locked || strictNetworkOffline)
                        }
                    }.huntSurface()
                }
            }
            Text(hosting.status).font(.caption).foregroundStyle(HuntReference.muted)
        }
    }
    private var satelliteSection: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            Text("Спутниковые карты QAZ TRAIL").font(.headline)
            Text("Sentinel-2, 10 м исходное разрешение, Z8–Z13. ESA WorldCover 2021 / Copernicus Sentinel-2 2025. Снимки не текущие.").font(.caption)
            HuntAction(title: "Получить спутниковый каталог", symbol: "satellite") {
                start { await tiles.refreshSatellite() }
            }.disabled(locked || strictNetworkOffline)
            let installedIDs = Set(tiles.installed.map(\.pack_id))
            let items = tiles.satelliteCatalog.sorted { a, b in
                guard let p = currentPosition else { return a.id < b.id }
                func distance(_ item: SatellitePackage) -> Double {
                    let b = item.bounds
                    return hypot((b[0]+b[2])/2-p.longitude, (b[1]+b[3])/2-p.latitude)
                }
                let da = distance(a), db = distance(b)
                return da == db ? a.id < b.id : da < db
            }
            ForEach(items.filter { matches($0.name + " " + $0.id, installed: installedIDs.contains($0.pack.pack_id)) }) { item in
                let ready = installedIDs.contains(item.pack.pack_id)
                VStack(alignment: .leading, spacing: 8) {
                    packageTitle(item.id, detail: size(item.size_bytes) + " · Z8–Z13 · \(item.year)", state: ready ? "Установлено" : "Доступно")
                    Text(item.name).font(.caption)
                    if !ready {
                        HuntAction(title: subscription.hasPro ? "Скачать спутник" : "Скачать · PRO", symbol: subscription.hasPro ? "arrow.down.circle" : "lock.fill") {
                            startPremium { await tiles.installSatellite(item) }
                        }.disabled(locked || strictNetworkOffline)
                    }
                }.huntSurface()
            }
            Text(tiles.message).font(.caption)
        }
    }
    private var roadsSection: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            Text("Дорожные сети").font(.headline)
            ForEach(hosting.routes.filter { matches($0.name, installed: hosting.installedRoutes.contains($0.id)) }) { item in
                let installed = hosting.installedRoutes.contains(item.id)
                if matches(item.name, installed: installed) {
                    VStack(alignment: .leading, spacing: 8) {
                        packageTitle(item.name, detail: size(item.bytes), state: installed ? "Установлено · по ID" : "Доступно")
                        HuntAction(title: installed ? "Проверить и обновить" : "Скачать", symbol: "arrow.down.circle") {
                            start { await hosting.installRoute(item) }
                        }.disabled(locked || strictNetworkOffline)
                    }.huntSurface()
                }
            }
        }
    }
    private var navigationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Valhalla").font(.headline)
            Text(valhalla.tilesInstalled ? "Пакет установлен" : "Пакет не установлен").font(.subheadline.bold())
            Text(valhalla.status).font(.caption).foregroundStyle(HuntReference.muted)
            HuntAction(title: "Проверить офлайн-навигацию", symbol: "arrow.clockwise") {
                start { await valhalla.downloadFromHosting() }
            }.disabled(locked || strictNetworkOffline)
            Text("Рельеф DEM: отдельный каталог пока не подключён.").font(.caption).foregroundStyle(HuntReference.muted)
        }.huntSurface()
    }
    private func packageTitle(_ name: String, detail: String, state: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
            Text(detail).font(.caption).foregroundStyle(HuntReference.muted)
            Text(state).font(.caption.bold()).foregroundStyle(HuntReference.green)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
