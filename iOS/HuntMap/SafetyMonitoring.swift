import Foundation
import SwiftUI
import UIKit
import CoreLocation
import Security

@MainActor final class SafetyMonitoring: ObservableObject {
    static let shared = SafetyMonitoring()
    @Published private(set) var status = "Мониторинг выключен"
    @Published private(set) var enabled = false
    private var token: String?
    var needsConsent: Bool { token == nil && !UserDefaults.standard.bool(forKey:"safety.monitoring.prompted") }
    func decline() { UserDefaults.standard.set(true, forKey:"safety.monitoring.prompted") }
    func acceptConsent() async {
        UserDefaults.standard.set(true, forKey:"safety.monitoring.prompted")
        UserDefaults.standard.set(true, forKey:"safety.monitoring.optIn")
        await enroll(label:UIDevice.current.model)
    }
    private var busy = false
    private var lastAttempt = Date.distantPast
    private let base = URL(string: "https://api.qaztrail.kz/v1/monitoring/")!
    private let account = "safety-monitoring-device"
    private var pendingRevoke: Bool {
        get { UserDefaults.standard.bool(forKey: "safety.monitoring.revoke") }
        set { UserDefaults.standard.set(newValue, forKey: "safety.monitoring.revoke") }
    }
    private var keyQuery: [String: Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"kz.huntmap.field.monitoring",
         kSecAttrAccount as String:account]
    }
    private init() {
        var query = keyQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data {
            token = String(data:data, encoding:.utf8)
        }
        enabled = token != nil && !pendingRevoke
        status = pendingRevoke ? "Ожидается отзыв согласия" : enabled ? "Ожидание GPS" : "Мониторинг выключен"
    }
    private func store(_ value: String) throws {
        var query = keyQuery
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let code = SecItemAdd(query as CFDictionary,nil)
        guard code == errSecSuccess else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(code)) }
        token = value
    }
    private func call(_ path:String, method:String, credential:String? = nil, body:[String:Any]? = nil) async throws -> Data {
        var req = URLRequest(url:base.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 15
        if let credential { req.setValue("Bearer "+credential,forHTTPHeaderField:"Authorization") }
        if let body {
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
        }
        let (data,response) = try await URLSession.shared.data(for:req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            throw NSError(domain:"SafetyMonitoring",code:http.statusCode,userInfo:[NSLocalizedDescriptionKey:"HTTP "+String(http.statusCode)])
        }
        return data
    }
    func enroll(label:String) async {
        guard !busy, token == nil, !pendingRevoke else { return }
        guard !UserDefaults.standard.bool(forKey:"hunt.network.strictOffline") else {status="Отключите строгий офлайн-режим для подключения";return}
        busy=true; defer {busy=false}
        do {
            let data=try await call("devices",method:"POST",body:["label":label,"consent":true,"consent_version":"safety-location-v1"])
            guard let result=try JSONSerialization.jsonObject(with:data) as? [String:Any],let value=result["token"] as? String else {throw URLError(.cannotParseResponse)}
            do {try store(value)} catch {_ = try? await call("consent",method:"DELETE",credential:value);throw error}
            enabled=true; status="Подключено. Ожидание GPS"
        } catch {status="Ошибка регистрации: "+error.localizedDescription}
    }
    func revoke() async {
        UserDefaults.standard.set(false, forKey:"safety.monitoring.optIn")
        enabled=false; pendingRevoke=true; status="Ожидается отзыв согласия"
        guard !busy else {return}
        busy=true;defer {busy=false}
        do {
            if let token {_ = try await call("consent",method:"DELETE",credential:token)}
            let result=SecItemDelete(keyQuery as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else {throw NSError(domain:NSOSStatusErrorDomain,code:Int(result))}
            token=nil;pendingRevoke=false;status="Мониторинг выключен"
        } catch {status="Передача остановлена. Повторите отзыв при наличии связи"}
    }
    func submit(_ fix:CLLocation) {
        if pendingRevoke {if !busy {Task {await revoke()}};return}
        if token == nil && !busy && UserDefaults.standard.bool(forKey:"safety.monitoring.optIn") && !UserDefaults.standard.bool(forKey:"hunt.network.strictOffline") && Date().timeIntervalSince(lastAttempt)>=60 {
            lastAttempt=Date(); Task {await enroll(label:UIDevice.current.model)};return
        }
        guard enabled,!busy,let token,
              !UserDefaults.standard.bool(forKey:"hunt.network.strictOffline"),
              Date().timeIntervalSince(lastAttempt)>=10 else {return}
        let body:[String:Any]=["lat":fix.coordinate.latitude,"lon":fix.coordinate.longitude,"accuracy":fix.horizontalAccuracy,"measured_at":fix.timestamp.timeIntervalSince1970]
        lastAttempt=Date();busy=true
        Task {
            defer {busy=false;if pendingRevoke {Task {await revoke()}}}
            guard enabled,!pendingRevoke else {return}
            do {_ = try await call("position",method:"PUT",credential:token,body:body)
                if enabled {status="GPS передан · "+Date().formatted(date:.omitted,time:.standard)}
            } catch let error as NSError where error.domain == "SafetyMonitoring" && error.code == 401 {
                // The administrator removed this device: stop retrying a dead credential.
                SecItemDelete(keyQuery as CFDictionary)
                self.token = nil; enabled = false
                UserDefaults.standard.set(false, forKey:"safety.monitoring.optIn")
                status = "Устройство отключено администратором"
            } catch {if enabled {status="Ошибка передачи: "+error.localizedDescription}}
        }
    }
}

struct SafetyMonitoringSettings: View {
    @ObservedObject private var monitor=SafetyMonitoring.shared
    @State private var label=UIDevice.current.model
    @State private var consent=false
    var body:some View {
        Section("Мониторинг безопасности") {
            Text("При подключении администратор QAZ TRAIL увидит название устройства и последнюю точную геопозицию. Передача выполняется автоматически при получении GPS и наличии сети. Последняя позиция отображается до 24 часов. Вы можете отозвать согласие.")
                .font(.caption)
            Text(monitor.status)
            if monitor.enabled || monitor.status.contains("отзыв") || monitor.status.contains("Повторите") {
                Button("Отключить и удалить позицию",role:.destructive){Task {await monitor.revoke()}}
            } else {
                TextField("Название устройства",text:$label)
                Toggle("Разрешаю передачу геопозиции администратору",isOn:$consent)
                Button("Подключить мониторинг"){Task {UserDefaults.standard.set(true,forKey:"safety.monitoring.optIn");await monitor.enroll(label:label)}}
                    .disabled(!consent || label.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
        }
    }
}
