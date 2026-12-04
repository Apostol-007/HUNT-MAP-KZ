# IMPLEMENTATION_REPORT — QAZ TRAIL 5.25.0 (133)

ТЗ QAZ_TRAIL_TZ.md. Рабочая ветка ci/startup-stability-5.21.3, родитель 62606ab796fc417de8b21cf13145f4fc308b87d4. Приёмка не завершена. Семь сценариев подтверждены пользователем на предыдущей версии 5.24.1, не независимым аудитом. Остальные не проверены. Предыдущий CI: Swift/server и IPA успешны, simulator failure (47091872505). Новый CI не подтверждён при записи отчёта. Linux не имеет Xcode; физический iPhone, реальные спутниковые пакеты и DEM не доступны исполнителю.

## Матрица требований

| ID | Статус | Ограничение и основание |
|---|---|---|
| OFF-01 | частично | Холодный запуск проверен пользователем на 5.24.1; новая сборка не проверена. Управляемые HTTP-сессии блокируются; SDK-трафик не измерен. Восстановление назначения и остановок, не камеры и прогресса. |
| OFF-02 | частично | Холодный запуск проверен пользователем на 5.24.1; новая сборка не проверена. Управляемые HTTP-сессии блокируются; SDK-трафик не измерен. Восстановление назначения и остановок, не камеры и прогресса. |
| OFF-03 | частично | Холодный запуск проверен пользователем на 5.24.1; новая сборка не проверена. Управляемые HTTP-сессии блокируются; SDK-трафик не измерен. Восстановление назначения и остановок, не камеры и прогресса. |
| OFF-04 | частично | Холодный запуск проверен пользователем на 5.24.1; новая сборка не проверена. Управляемые HTTP-сессии блокируются; SDK-трафик не измерен. Восстановление назначения и остановок, не камеры и прогресса. |
| OFF-05 | частично | Холодный запуск проверен пользователем на 5.24.1; новая сборка не проверена. Управляемые HTTP-сессии блокируются; SDK-трафик не измерен. Восстановление назначения и остановок, не камеры и прогресса. |
| MAP-01 | частично | MapLibre, PMTiles, отдельный импорт спутниковых MBTiles, гибрид. Нет подтверждённого спутникового покрытия, топографического рендера, горизонталей и hillshade. |
| MAP-02 | частично | MapLibre, PMTiles, отдельный импорт спутниковых MBTiles, гибрид. Нет подтверждённого спутникового покрытия, топографического рендера, горизонталей и hillshade. |
| MAP-03 | частично | MapLibre, PMTiles, отдельный импорт спутниковых MBTiles, гибрид. Нет подтверждённого спутникового покрытия, топографического рендера, горизонталей и hillshade. |
| MAP-04 | частично | MapLibre, PMTiles, отдельный импорт спутниковых MBTiles, гибрид. Нет подтверждённого спутникового покрытия, топографического рендера, горизонталей и hillshade. |
| MAP-05 | частично | MapLibre, PMTiles, отдельный импорт спутниковых MBTiles, гибрид. Нет подтверждённого спутникового покрытия, топографического рендера, горизонталей и hillshade. |
| MAP-06 | частично | MapLibre, PMTiles, отдельный импорт спутниковых MBTiles, гибрид. Нет подтверждённого спутникового покрытия, топографического рендера, горизонталей и hillshade. |
| NAV-01 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| NAV-02 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| NAV-03 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| NAV-04 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| NAV-05 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| NAV-06 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| NAV-07 | частично | Valhalla автомобиль/пешком, альтернативы, остановки, ETA, азимут, сохранение намерения маршрута. Нет велосипеда/внедорожного профиля, перестановки остановок, гарантии дальности, восстановления прогресса и фонового голоса. |
| GPS-01 | частично | CoreLocation, возраст и точность, вертикальная точность, режимы GPS. Фоновое GNSS и потеря сигнала требуют устройства. |
| GPS-02 | частично | CoreLocation, возраст и точность, вертикальная точность, режимы GPS. Фоновое GNSS и потеря сигнала требуют устройства. |
| GPS-03 | частично | CoreLocation, возраст и точность, вертикальная точность, режимы GPS. Фоновое GNSS и потеря сигнала требуют устройства. |
| GPS-04 | частично | CoreLocation, возраст и точность, вертикальная точность, режимы GPS. Фоновое GNSS и потеря сигнала требуют устройства. |
| TRK-01 | частично | Журнал точек, запись, автопауза, архив и редактор уже имеются; 12 часов, импорт/экспорт всех форматов и фон не подтверждены. |
| TRK-02 | частично | Журнал точек, запись, автопауза, архив и редактор уже имеются; 12 часов, импорт/экспорт всех форматов и фон не подтверждены. |
| TRK-03 | частично | Журнал точек, запись, автопауза, архив и редактор уже имеются; 12 часов, импорт/экспорт всех форматов и фон не подтверждены. |
| TRK-04 | частично | Журнал точек, запись, автопауза, архив и редактор уже имеются; 12 часов, импорт/экспорт всех форматов и фон не подтверждены. |
| TRK-05 | частично | Журнал точек, запись, автопауза, архив и редактор уже имеются; 12 часов, импорт/экспорт всех форматов и фон не подтверждены. |
| TRK-06 | частично | Журнал точек, запись, автопауза, архив и редактор уже имеются; 12 часов, импорт/экспорт всех форматов и фон не подтверждены. |
| RET-01 | частично | TrackReturnTracker и RecordedTrackFollow имеются; восстановление прогресса не реализовано, полевые испытания отсутствуют. |
| RET-02 | частично | TrackReturnTracker и RecordedTrackFollow имеются; восстановление прогресса не реализовано, полевые испытания отсутствуют. |
| RET-03 | частично | TrackReturnTracker и RecordedTrackFollow имеются; восстановление прогресса не реализовано, полевые испытания отсутствуют. |
| RET-04 | частично | TrackReturnTracker и RecordedTrackFollow имеются; восстановление прогресса не реализовано, полевые испытания отсутствуют. |
| RET-05 | частично | TrackReturnTracker и RecordedTrackFollow имеются; восстановление прогресса не реализовано, полевые испытания отсутствуют. |
| DEM-01 | частично | Реальный импорт HGT и высота точки с NoData, формат SRTM EGM96. Нет профиля DEM, hillshade, горизонталей, уклона и влияния на ETA. |
| DEM-02 | частично | Реальный импорт HGT и высота точки с NoData, формат SRTM EGM96. Нет профиля DEM, hillshade, горизонталей, уклона и влияния на ETA. |
| DEM-03 | частично | Реальный импорт HGT и высота точки с NoData, формат SRTM EGM96. Нет профиля DEM, hillshade, горизонталей, уклона и влияния на ETA. |
| HNT-01 | частично | Геозоны, карточки, BoundaryEngine и импорт имеются; полнота атрибутов, индекс, журнал и правовые данные не проверены. |
| HNT-02 | частично | Геозоны, карточки, BoundaryEngine и импорт имеются; полнота атрибутов, индекс, журнал и правовые данные не проверены. |
| HNT-03 | частично | Геозоны, карточки, BoundaryEngine и импорт имеются; полнота атрибутов, индекс, журнал и правовые данные не проверены. |
| HNT-04 | частично | Геозоны, карточки, BoundaryEngine и импорт имеются; полнота атрибутов, индекс, журнал и правовые данные не проверены. |
| HNT-05 | частично | Геозоны, карточки, BoundaryEngine и импорт имеются; полнота атрибутов, индекс, журнал и правовые данные не проверены. |
| WPT-01 | частично | Метки, редактор, маршрутизация и backup имеются; полнота полей и форматов не проверена. |
| WPT-02 | частично | Метки, редактор, маршрутизация и backup имеются; полнота полей и форматов не проверена. |
| TLS-01 | частично | Компас, измерения, астрономия имеются; барометр и UTM не подтверждены. |
| TLS-02 | частично | Компас, измерения, астрономия имеются; барометр и UTM не подтверждены. |
| TLS-03 | частично | Компас, измерения, астрономия имеются; барометр и UTM не подтверждены. |
| SRC-01 | частично | SQLite FTS и ближайший адрес, пользователь подтвердил базовый поиск. Не подтверждены RTree, опечатки, транслитерация, региональная сортировка. |
| SRC-02 | частично | SQLite FTS и ближайший адрес, пользователь подтвердил базовый поиск. Не подтверждены RTree, опечатки, транслитерация, региональная сортировка. |
| SRC-03 | частично | SQLite FTS и ближайший адрес, пользователь подтвердил базовый поиск. Не подтверждены RTree, опечатки, транслитерация, региональная сортировка. |
| PKG-01 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PKG-02 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PKG-03 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PKG-04 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PKG-05 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PKG-06 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PKG-07 | частично | PMTiles/MBTiles/Valhalla/SQLite/HGT, SHA для существующих пакетов. Нет доверенного ключа, единой схемы покрытия и полного отката. |
| PWR-01 | частично | Три режима GPS, существующая запись; нет измерений автономности и подтверждения предупреждений. |
| PWR-02 | частично | Три режима GPS, существующая запись; нет измерений автономности и подтверждения предупреждений. |
| SFT-01 | частично | FieldModeScreen и EmergencyScreen имеются; полнота предупреждений не проверена. |
| SFT-02 | частично | FieldModeScreen и EmergencyScreen имеются; полнота предупреждений не проверена. |
| SFT-03 | частично | FieldModeScreen и EmergencyScreen имеются; полнота предупреждений не проверена. |
| UI-01 | частично | Существующие экраны сохранены, новые настройки и импорт; полная локализация KK/светлая тема не реализованы. |
| UI-02 | частично | Существующие экраны сохранены, новые настройки и импорт; полная локализация KK/светлая тема не реализованы. |
| UI-03 | частично | Существующие экраны сохранены, новые настройки и импорт; полная локализация KK/светлая тема не реализованы. |
| UI-04 | частично | Существующие экраны сохранены, новые настройки и импорт; полная локализация KK/светлая тема не реализованы. |
| UI-05 | частично | Существующие экраны сохранены, новые настройки и импорт; полная локализация KK/светлая тема не реализованы. |
| DAT-01 | частично | Резервные копии и журнал имеются; миграции, защита файлов и приватность логов требуют проверки. |
| DAT-02 | частично | Резервные копии и журнал имеются; миграции, защита файлов и приватность логов требуют проверки. |
| DAT-03 | частично | Резервные копии и журнал имеются; миграции, защита файлов и приватность логов требуют проверки. |
| DIA-01 | частично | Готовность GPS, голосов, карт, адресов, Valhalla, угодий, DEM и счётчики; проверка наличия не равна проверке покрытия. Экспорт диагностики существующий. |
| DIA-02 | частично | Готовность GPS, голосов, карт, адресов, Valhalla, угодий, DEM и счётчики; проверка наличия не равна проверке покрытия. Экспорт диагностики существующий. |
| EXT-01 | заблокировано | Не предоставлены устройства, подтверждённые SDK и протоколы; интерфейс внешних источников не реализован. |
| EXT-02 | заблокировано | Не предоставлены устройства, подтверждённые SDK и протоколы; интерфейс внешних источников не реализован. |

## Изменённые файлы и проверки

- MainView, SavedRouteIntent: сохранение назначения и оставшихся остановок; восстановление только через пересчёт с GPS, пользователь подтверждает начало ведения.
- OfflineMapView, OfflineTiles, OfflineManagerScreen: отдельный спутниковый импорт и выбор, растровая подложка без удалённого fallback; заявленный тип подтверждает пользователь.
- HGTGrid, LocalTerrainStore, HGTGridTests: SRTM point elevation, signed samples, NoData, размер и имя; тесты добавлены, исполнение в CI не подтверждено.
- HuntNetworkPolicy, OfflineTiles, StartupSync: счётчики, закрыт обход HTTP в legacy raster, автообновление opt-in. Не сетевой трассировщик.
- FieldModel, HuntSettingsScreen: вертикальная точность, фильтр timestamp, режимы GPS.
- README, project.yml, source-level contract tests: документация, версия и регрессионные проверки.

Команды: `swift test --package-path Core`, `pytest server/tests`, `xcodegen generate --spec iOS/project.yml` (в macOS), workflow ios-unsigned-ipa. Все цели производительности из ТЗ — не измерены (20 повторов, p95, 12 часов); не заявлены достигнутыми. Требуются лицензированные снимки, SRTM, проверка покрытия и физическое устройство. Definition of Done не достигнут.

## Дополнение 5.25.1 (134)

DEM-01: профиль по маршруту с максимум 512 станциями, минимум/максимум, набор/спуск без соединения NoData. DEM-03 не реализован. PKG-04/DIA-01: проверка SHA-256 установленных PMTiles/MBTiles без удаления, проверка bbox текущей позиции (не гарантия тайлов). Исправлен устаревший тест startup weather: загрузка кэша без сети. CI 47101713502: IPA success, Swift/server failure из-за старого assertion; Geofabrik недоступен в 47101713461, публикация адресной базы не подтверждена. Новые тесты TerrainProfileTests добавлены, результат CI не известен. Остальные ограничения сохраняются.

## 5.25.2 (135)
SRC-01/03, PKG-07: canonical address generator uses schema_version=1, addresses/address_fts, optional RTree and catalog matching iOS. Legacy installed database remains supported. OSM named places, roads and POI are included when tagged; no claim of exhaustive official addresses. Fixture runs before Geofabrik download; external availability remains a blocker. Existing database is not replaced by this commit. New CI not verified at commit time.

## 5.25.3 (136)
SRC-01/OFF-03: automatic address suggestions are local only; explicit search may use MapKit if online and no local matches. NAV-02: stop reordering. DAT-02: move backup encoding and writing off the main thread; expose stable ShareLink identifier and wait for asynchronous completion in UI test. Previous 5.25.2 IPA, Core/server and address build passed; simulator failed three tests. Observation persistence and map screenshot failures remain unconfirmed. New CI pending.

## 5.25.4 (137)
SRC-01/PKG-02: attach SQLite importer to shared controls so both search and offline manager can import; refresh summary after installation. HNT/DAT: sanitize invalid GPS metadata before creating observation. UI regression tests wait for actual save completion and use screen screenshot rather than app snapshot; app foreground assertions retained. CI on 5.25.3: IPA/Core/server/address success, simulator still running at inspection. New build not yet verified.

## Additional NAV-01 implementation
Valhalla bicycle profile and conservative local-road preference using auto costing with reduced highway/toll preference. This is not verified off-road accessibility or a true 4×4 terrain model. Legacy GeoJSON graph explicitly refuses both new profiles rather than silently routing as a car. New profile selector and ETA defaults. Real device tests and full specification acceptance remain outstanding.

## 5.25.6 (139)
MAP-01/02: share one style resolver for creation and updates, preserve raster-only satellite style, deduplicate style requests and update delegate flags before requesting a new style. This fixes a concrete style inconsistency; cause of XCTest connection loss is not proven. NAV-01: update outdated source contract to cover all four costing profiles, expand executable Core profile assertions. Previous 5.25.5: IPA/address success, Core tests passed but server contract failed, simulator 8/9 passed (map transition lost XCTest connection). New CI pending; no full module acceptance asserted.

## 5.25.7 (140)
PKG-02: accept HTTP 206 only when resuming the same catalog hash; retain full size, HTTPS host and SHA-256 validation before atomic installation. DEM-01: profile from recorded-track preview for continuous tracks, explicit refusal for discontinuities; sample grades exclude NoData and zero distance, tested with fixture. No slope-based ETA, hillshade or contour claims. Prior 5.25.6 IPA/Core/server/address success; simulator cancelled. New CI pending.

## 5.25.8 (141)
DAT-02: separate read-only backup source validation from destructive restore restrictions; require loaded/readable field storage; validate archive round-trip before publishing share URL, keep encoding and file writes off main actor. Explicit UIKit activity sheet and accessible status/error; UI test reports actual failure and scrolls to reveal lazy form row. 5.25.7 CI IPA/Core/server/address succeeded; simulator 8/9, backup failed, map transition passed. New CI pending; cause of previous backup failure not proven, full acceptance outstanding.

## 5.25.9 (142)
SRC/PKG: operator confirmed address V2 publication on Hoster.kz cloud via HTTPS; 473350144 bytes, 1478918 records, SHA-256, SQLite schema and HTTP 206 validated. iOS endpoint migrated; resume identity includes URL and digest to reject previous-host resume data; no automatic network fallback. Existing installed data unchanged. Added source contract regression test. CI and physical iPhone acceptance pending. Other data migration remains open.

## 5.26.0 (143)
MAP/PKG: Satellite catalog UI, nearest-cell ordering, explicit fetch, validated manifest, 4 MiB range transfers and hash-bound partial file, static Nginx ETag compatibility, raster validation and satellite classification. Existing local maps preserved. Catalog unsigned, no automatic fallback. CI and on-device acceptance pending. Server operator confirmed four generated cells and bulk builder start, not national coverage.
