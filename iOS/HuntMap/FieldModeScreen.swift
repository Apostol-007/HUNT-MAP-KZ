import SwiftUI
import UIKit
import HuntCore

struct FieldModeScreen: View {
    @ObservedObject var model: FieldModel
    let onReturn: (Track) -> Void
    var onClose: (() -> Void)? = nil
    @ObservedObject private var subscription = SubscriptionStore.shared
    @State private var showSubscription = false
    @State private var targetID: UUID?
    @State private var solar: FieldAstronomy.Events?
    @State private var previousBatteryMonitoring = false
    @State private var confirmReturn = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var emergency = false
    @State private var confirmStop = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { clock in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Полевой режим").font(.headline).accessibilityIdentifier("field_screen_ready")
                        gpsStatus(at: clock.date)
                        recordingControls
                        returnControl(at: clock.date)
                        HuntAction(title: "Экстренная помощь", symbol: "cross.case") { emergency = true }
                            .accessibilityIdentifier("field_sos")
                        FieldCompass(heading: freshHeading(at: clock.date), trueNorth: model.fieldHeadingIsTrue)
                            .huntSurface()
                        targetCard(at: clock.date)
                        metrics(at: clock.date)
                        originCard(at: clock.date)
                        tripComputer(at: clock.date)
                        gnssDiagnostics(at: clock.date)
                        Text(model.status).font(.caption).foregroundStyle(HuntReference.muted)
                        if !subscription.hasPro {
                            HuntAction(title: "Полевой компьютер · PRO", symbol: "lock.fill") { showSubscription = true }
                        }
                    }.padding(.horizontal, 18).padding(.vertical, 14)
                }
            }
            .background(HuntReference.background.ignoresSafeArea())
            .navigationTitle("Полевой режим")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { close() }.accessibilityIdentifier("field_close") } }
            .sheet(isPresented: $emergency) { EmergencyScreen(model: model).huntModal() }
            .sheet(isPresented: $showSubscription) { SubscriptionScreen().huntModal() }
            .alert("Вернуться по записанному пути?", isPresented: $confirmReturn) {
                Button("Начать возвращение") {
                    guard let track = model.currentTrack, canReturn(at: Date()) else { return }
                    onReturn(track)
                    close()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Будет использована обратная последовательность уже записанных GPS-точек. Запись не остановится. Учитывайте реальные препятствия и разрывы трека.")
            }
            .confirmationDialog("Завершить запись маршрута?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Завершить", role: .destructive) { model.stopTrack() }
                Button("Отмена", role: .cancel) {}
            }
        }
        .onAppear {
            previousBatteryMonitoring = UIDevice.current.isBatteryMonitoringEnabled
            UIDevice.current.isBatteryMonitoringEnabled = true
            model.startFieldHeading()
        }
        .onDisappear {
            model.stopFieldHeading()
            UIDevice.current.isBatteryMonitoringEnabled = previousBatteryMonitoring
        }
        .task(id: solarKey) {
            guard subscription.hasPro, let point = model.coordinate else { solar = nil; return }
            let day = Date()
            let zone = TimeZone.current
            let result = await Task.detached(priority: .utility) { FieldAstronomy.calculate(date: day, point: point, timeZone: zone) }.value
            if !Task.isCancelled { solar = result }
        }
        .onChange(of: phase) { _, value in
            if value == .active { model.startFieldHeading() }
            else { model.stopFieldHeading() }
        }
    }

    private func close() { if let onClose { onClose() } else { dismiss() } }
    private func fresh(_ now: Date) -> Bool {
        guard let at = model.fieldFixTime else { return false }
        return now.timeIntervalSince(at) < 30 && now.timeIntervalSince(at) >= -5
    }
    private func freshHeading(at now: Date) -> Double? {
        guard let time = model.fieldHeadingTime, now.timeIntervalSince(time) >= -5, now.timeIntervalSince(time) < 15,
              let accuracy = model.fieldHeadingAccuracy, accuracy <= 45 else { return nil }
        return model.fieldHeading
    }
    private func gpsStatus(at now: Date) -> some View {
        let valid = fresh(now)
        return HStack {
            Image(systemName: valid ? "location.fill" : "location.slash")
                .foregroundStyle(valid ? HuntReference.green : Color.orange)
            Text(valid ? "GPS ±" + fieldNumber(model.accuracy, digits: 0) + " м" : "Нет свежей GPS-позиции")
                .font(.subheadline.bold())
            Spacer()
            let charge = UIDevice.current.batteryLevel
            Label(charge >= 0 ? "\(Int(charge * 100))%" : "—", systemImage: charge >= 0 && charge <= 0.2 ? "battery.25" : "battery.75")
                .font(.caption.bold()).foregroundStyle(charge >= 0 && charge <= 0.2 ? Color.orange : HuntReference.muted)
        }.huntSurface()
    }
    private func gnssDiagnostics(at now: Date) -> some View {
        DisclosureGroup("GNSS · диагностика") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Разрешение: " + model.fieldPermissionLabel)
                Text("Фоновая сессия: " + (model.backgroundGPSReady ? "Разрешена и активирована" : "Не активирована"))
                if model.fieldPermissionLabel == "При использовании" {
                    Button("Разрешить фоновую геолокацию") { model.requestBackgroundGPS() }.buttonStyle(.bordered)
                }
                Text("Точная геопозиция: " + (model.fieldReducedAccuracy ? "Ограничена iOS" : "Не ограничена настройкой iOS"))
                Text("Источник: " + (fresh(now) ? model.fieldSource : "Нет свежей позиции"))
                Text("Возраст: " + (fresh(now) ? model.fieldFixTime.map { String(Int(max(0, now.timeIntervalSince($0)))) + " с" } ?? "—" : "—"))
                Text("Вертикальная точность: " + fieldNumber(fresh(now) ? model.fieldVerticalAccuracy : nil, digits: 1) + " м")
                Text("Точность скорости: " + fieldNumber(fresh(now) ? model.fieldSpeedAccuracy : nil, digits: 1) + " км/ч")
                Text("Курс: " + fieldNumber(fresh(now) ? model.fieldCourse : nil, digits: 0) + "°")
                Text("Точность курса: " + fieldNumber(fresh(now) ? model.fieldCourseAccuracy : nil, digits: 0) + "°")
                Text("Точность компаса: " + fieldNumber(freshHeading(at: now) != nil ? model.fieldHeadingAccuracy : nil, digits: 0) + "°")
                Text("GPS, ГЛОНАСС, Galileo, BeiDou и другие системы используются по возможностям устройства. Core Location не раскрывает состав спутников и может использовать Wi-Fi или мобильную сеть.")
                    .foregroundStyle(HuntReference.muted)
            }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
        }.huntSurface().accessibilityIdentifier("gnss_diagnostics")
    }
    private func metrics(at now: Date) -> some View {
        let valid = fresh(now)
        let distance = model.currentTrack?.distanceMeters
        let elapsed = model.currentTrack?.elapsed(at: now)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
            FieldMetricTile(title: "Скорость", value: fieldNumber(valid ? model.fieldSpeed : nil, digits: 1), unit: "км/ч")
            FieldMetricTile(title: "Высота", value: fieldNumber(valid ? model.fieldAltitude : nil, digits: 0), unit: "м")
            FieldMetricTile(title: "Пройдено", value: fieldNumber(distance.map { $0 / 1000 }, digits: 2), unit: "км")
            FieldMetricTile(title: "Время с начала", value: elapsed.map { fieldDuration($0) } ?? "—", unit: "ч:мин:сек")
        }
    }
    private func originCard(at now: Date) -> some View {
        let origin = model.currentTrack?.fixes.first?.point
        let current = fresh(now) ? model.coordinate : nil
        let distance = origin.flatMap { first in current.map { GeoMath.meters(first, $0) } }
        return VStack(alignment: .leading, spacing: 8) {
            Text("До исходной точки по прямой").font(.subheadline).foregroundStyle(HuntReference.muted)
            Text(distance.map { fieldNumber($0 / 1000, digits: 2) + " км" } ?? "—")
                .font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
            Text("Исходная точка — первый сохранённый GPS-замер текущего трека.")
                .font(.caption).foregroundStyle(HuntReference.muted)
        }.huntSurface()
    }
    private func canReturn(at now: Date) -> Bool {
        guard fresh(now), let accuracy = model.accuracy, accuracy <= 50,
              let track = model.currentTrack, track.fixes.count >= 2 else { return false }
        return track.distanceMeters >= 15 && !track.hasDiscontinuity
    }
    private func returnControl(at now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HuntAction(title: "Вернуться по треку", symbol: "arrow.uturn.backward", primary: true) {
                confirmReturn = true
            }
            .disabled(!canReturn(at: now))
            .opacity(canReturn(at: now) ? 1 : 0.45)
            .accessibilityIdentifier("field_return")
            if !canReturn(at: now) {
                Text(model.currentTrack?.hasDiscontinuity == true ? "Трек содержит разрывы. Возвращение через неизвестный участок заблокировано." : "Нужны свежая GPS-позиция и записанный путь не менее 15 м.")
                    .font(.caption).foregroundStyle(HuntReference.muted)
            }
        }
    }

    private var solarKey: String {
        guard subscription.hasPro, let point = model.coordinate else { return "unavailable" }
        return "\(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970)|\(TimeZone.current.identifier)|\((point.latitude * 20).rounded())|\((point.longitude * 20).rounded())"
    }
    private func targetCard(at now: Date) -> some View {
        let target = targetID.flatMap { id in model.markers.first(where: { $0.id == id }) }?.coordinate ?? (targetID == nil ? model.currentTrack?.fixes.first?.point : nil)
        let position = fresh(now) ? model.coordinate : nil
        let distance = position.flatMap { p in target.map { GeoMath.meters(p,$0) } }
        let bearing = position.flatMap { p in target.flatMap { FieldNavigation.bearing(from:p,to:$0) } }
        let usableBearing = distance.map { $0 > max(10, model.accuracy ?? 50) } == true ? bearing : nil
        let turn = usableBearing.flatMap { value in
            model.fieldHeadingIsTrue && (model.fieldHeadingAccuracy ?? 180) <= 25 ? freshHeading(at: now).flatMap { FieldNavigation.relativeTurn(target:value, heading:$0) } : nil
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Навигация к точке").font(.headline)
            Picker("Цель", selection: $targetID) {
                Text("Начало трека").tag(nil as UUID?)
                ForEach(model.markers) { marker in Text(marker.title).tag(Optional(marker.id)) }
            }.pickerStyle(.menu)
            HStack(spacing: 16) {
                if let turn {
                    Image(systemName: "location.north.line.fill").font(.system(size: 42))
                        .rotationEffect(.degrees(turn)).foregroundStyle(HuntReference.green)
                        .accessibilityLabel("Относительное направление")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(distance.map { fieldNumber($0 / 1000, digits: 2) + " км" } ?? "—").font(.title.bold()).monospacedDigit()
                    Text("Истинный азимут: " + fieldNumber(usableBearing, digits: 0) + "°").font(.subheadline)
                    if let turn { Text(abs(turn) < 10 ? "Прямо" : (turn > 0 ? "Вправо " : "Влево ") + fieldNumber(abs(turn), digits: 0) + "°").font(.caption) }
                    else if distance != nil { Text("Стрелка недоступна: нет точного истинного курса или цель слишком близко.").font(.caption) }
                }
            }
            HStack(spacing: 8) {
                HuntAction(title: "Метка", symbol: "mappin.and.ellipse") { model.addMarker(kind: "Точка") }
                HuntAction(title: "Лагерь", symbol: "tent") { model.addMarker(kind: "Лагерь") }
            }.disabled(!fresh(now) || (model.accuracy ?? .infinity) > 50)
            Text("Азимут по прямой, не маршрут. Проверяйте рельеф, препятствия и границы.").font(.caption).foregroundStyle(HuntReference.muted)
        }.huntSurface()
    }
    @ViewBuilder private func tripComputer(at now: Date) -> some View {
        if subscription.hasPro {
            let stats = model.currentTrack?.statistics
            let estimate = stats.flatMap { stat in
                FieldNavigation.returnDuration(distance:stat.distance, movingSpeed:stat.averageMovingSpeed,
                    movingSeconds:stat.movingSeconds, hasGap:model.currentTrack?.hasDiscontinuity ?? true)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Полевой компьютер · PRO").font(.headline)
                LazyVGrid(columns:[GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    FieldMetricTile(title: "В движении", value: stats.map { fieldDuration($0.movingSeconds) } ?? "—", unit: "ч:мин:сек")
                    FieldMetricTile(title: "Остановки", value: stats.map { fieldDuration($0.stoppedSeconds) } ?? "—", unit: "ч:мин:сек")
                    FieldMetricTile(title: "Средняя в движении", value: fieldNumber(stats?.averageMovingSpeed.map { $0 * 3.6 }, digits: 1), unit: "км/ч")
                    FieldMetricTile(title: "Макс. скорость", value: fieldNumber(stats?.maximumSpeed.map { $0 * 3.6 }, digits: 1), unit: "км/ч")
                    FieldMetricTile(title: "Набор высоты", value: fieldNumber(stats?.ascent, digits: 0), unit: "м")
                    FieldMetricTile(title: "Сброс высоты", value: fieldNumber(stats?.descent, digits: 0), unit: "м")
                }
                Text("Возврат всего трека при прежнем темпе: " + (estimate.map { fieldDuration($0) } ?? "—")).font(.subheadline.bold())
                Text("Оценка по записанной дистанции, без остановок и поправки на рельеф. Не гарантия времени прибытия.").font(.caption).foregroundStyle(HuntReference.muted)
                if fresh(now), let sunset = solar?.sunset {
                    Text("Закат: " + sunset.formatted(date: .omitted, time: .shortened))
                    Text(sunset > now ? "До заката: " + fieldDuration(sunset.timeIntervalSince(now)) : "Солнце уже зашло").font(.subheadline.bold())
                    if let estimate, sunset > now, estimate >= sunset.timeIntervalSince(now) {
                        Label("Расчётный возврат может занять оставшееся светлое время", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    }
                    Text("Расчёт для открытого горизонта; горы и погода могут сократить светлое время.").font(.caption).foregroundStyle(HuntReference.muted)
                }
            }.huntSurface()
        }
    }

    private var recordingControls: some View {
        VStack(spacing: 10) {
            if model.recording {
                HStack(spacing: 8) {
                    HuntAction(title: model.paused ? "Продолжить" : "Пауза", symbol: model.paused ? "play.fill" : "pause.fill") { model.togglePause() }
                    HuntAction(title: "Завершить", symbol: "stop.fill") { confirmStop = true }
                }
            } else {
                HuntAction(title: "Начать запись", symbol: "record.circle", primary: true) { model.startTrack() }
                    .accessibilityIdentifier("field_record")
            }
        }
    }
}

private struct FieldMetricTile: View {
    let title: String
    let value: String
    let unit: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(HuntReference.muted)
            Text(value).font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.65).lineLimit(1)
            Text(unit).font(.caption2).foregroundStyle(HuntReference.green)
        }.huntSurface()
    }
}

private struct FieldCompass: View {
    let heading: Double?
    let trueNorth: Bool
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().strokeBorder(HuntReference.separator, lineWidth: 1)
                ForEach(0..<36, id: \.self) { index in
                    Rectangle().fill(index % 3 == 0 ? Color.white : HuntReference.muted)
                        .frame(width: index % 3 == 0 ? 2 : 1, height: index % 3 == 0 ? 10 : 5)
                        .offset(y: -87).rotationEffect(.degrees(Double(index) * 10))
                }
                VStack {
                    Text("С").foregroundStyle(HuntReference.green)
                    Spacer()
                    Text("Ю")
                }.padding(.vertical, 18)
                HStack {
                    Text("З")
                    Spacer()
                    Text("В")
                }.padding(.horizontal, 18)
                if let heading {
                    VStack(spacing: 0) {
                        Image(systemName: "arrowtriangle.up.fill").foregroundStyle(HuntReference.green)
                        Spacer()
                    }.frame(height: 144).rotationEffect(.degrees(heading))
                }
                Text(heading.map { String(Int($0.rounded()) % 360) + "°" } ?? "—")
                    .font(.system(size: 38, weight: .semibold, design: .rounded)).monospacedDigit()
            }.font(.caption.bold()).frame(width: 200, height: 200)
            Text(heading == nil ? "Компас недоступен" : (trueNorth ? "Истинный север · направление телефона" : "Магнитный север · направление телефона"))
                .font(.caption).foregroundStyle(HuntReference.muted).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }
}

struct EmergencyScreen: View {
    @ObservedObject var model: FieldModel
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var copied = false
    @State private var confirmCall = false
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { clock in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Экстренная помощь").font(.headline).accessibilityIdentifier("sos_screen_ready")
                        locationCard(now: clock.date)
                        if let last = model.lastKnownPosition {
                            let message = locationMessage(last)
                            HuntAction(title: copied ? "Скопировано" : "Копировать координаты", symbol: "doc.on.doc") {
                                UIPasteboard.general.string = message
                                copied = true
                            }.accessibilityIdentifier("sos_copy")
                            ShareLink(item: message) {
                                Label("Поделиться местоположением", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 56)
                                    .foregroundStyle(HuntReference.green)
                                    .background(HuntReference.card, in: RoundedRectangle(cornerRadius: 12))
                            }.accessibilityIdentifier("sos_share")
                        }
                        Button { confirmCall = true } label: {
                            Label("Экстренный вызов 112", systemImage: "phone.fill")
                                .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                                .foregroundStyle(.white).background(Color.red.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain).accessibilityIdentifier("sos_call")
                        Text("Для вызова и передачи координат может потребоваться связь. Приложение не подтверждает доставку или вызов помощи.")
                            .font(.caption).foregroundStyle(HuntReference.muted)
                    }.padding(.horizontal, 18).padding(.vertical, 14)
                }
            }
            .background(HuntReference.background.ignoresSafeArea())
            .navigationTitle("Экстренная помощь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { if let onClose { onClose() } else { dismiss() } }.accessibilityIdentifier("sos_close") } }
            .confirmationDialog("Позвонить 112?", isPresented: $confirmCall, titleVisibility: .visible) {
                Button("Позвонить") { if let url = URL(string: "tel:112") { openURL(url) } }
                Button("Отмена", role: .cancel) {}
            }
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true; model.requestGPS() }
        .onDisappear { UIDevice.current.isBatteryMonitoringEnabled = false }
    }
    private func locationCard(now: Date) -> some View {
        let battery = UIDevice.current.batteryLevel
        return VStack(alignment: .leading, spacing: 10) {
            Text("Последнее известное местоположение").font(.subheadline.bold())
            if let last = model.lastKnownPosition {
                Text(String(format: "%.6f°, %.6f°", last.point.latitude, last.point.longitude))
                    .font(.system(size: 24, weight: .semibold, design: .monospaced)).minimumScaleFactor(0.6).lineLimit(1)
            } else { Text("GPS-позиция отсутствует").foregroundStyle(.orange) }
            Text("Точность: ±" + fieldNumber(model.lastKnownPosition?.accuracy, digits: 0) + " м")
            if let time = model.lastKnownPosition?.time {
                Text("Замер: " + time.formatted(date: .abbreviated, time: .standard))
                if now.timeIntervalSince(time) >= 30 { Text("Позиция устарела: " + fieldDuration(now.timeIntervalSince(time)) + " назад").foregroundStyle(.orange) }
            }
            Text("Заряд: " + (battery >= 0 ? String(Int(battery * 100)) + "%" : "—"))
        }.font(.subheadline).huntSurface()
    }
    private func locationMessage(_ last: FieldModel.LastKnownPosition) -> String {
        let p = last.point
        let coords = String(format: "%.6f, %.6f", p.latitude, p.longitude)
        let time = last.time.formatted(date: .abbreviated, time: .standard)
        return "QAZ TRAIL\nПоследняя GPS-позиция: " + coords + "\nВремя замера: " + time + "\nТочность: " + fieldNumber(last.accuracy, digits: 0) + " м\nhttps://maps.google.com/?q=" + String(format: "%.6f,%.6f", p.latitude, p.longitude)
    }
}

private func fieldNumber(_ value: Double?, digits: Int) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.*f", digits, value)
}
private func fieldDuration(_ seconds: TimeInterval) -> String {
    let n = Int(max(0, seconds))
    return String(format: "%02d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
}
