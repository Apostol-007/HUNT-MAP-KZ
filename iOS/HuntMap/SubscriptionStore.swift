import SwiftUI
import StoreKit

/// The same entitlement unlocks both subscription durations. No editable
/// preferences or local demo flags can grant PRO. The owner's admin panel
/// decides only whether paid mode is on: while it is off, PRO features are free
/// for everyone (qaztrail.kz/v1/pro/status, last answer kept for offline use).
@MainActor final class SubscriptionStore: ObservableObject {
    static let shared = SubscriptionStore()
    static let monthlyID = "kz.huntmap.field.pro.monthly"
    static let annualID = "kz.huntmap.field.pro.annual"
    static let ids: Set<String> = [monthlyID, annualID]
    @Published private(set) var products: [Product] = []
    @Published private(set) var activeUntil: Date?
    @Published private(set) var checked = false
    @Published private(set) var busy = false
    @Published private(set) var message = ""
    private var listener: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var generation = 0
    private static let paidModeKey = "qaz.pro.paidMode"
    /// Server switch from the admin panel; until the server first says otherwise, everything is free.
    @Published private(set) var paidMode = UserDefaults.standard.bool(forKey: SubscriptionStore.paidModeKey)
    /// Active App Store subscription.
    var subscribed: Bool { activeUntil.map { $0 > Date() } ?? false }
    /// PRO features available: paid mode off, or a valid subscription.
    var hasPro: Bool { !paidMode || subscribed }

    private struct ModeAnswer: Decodable { let paid: Bool }
    func refreshPaidMode() async {
        guard !HuntNetworkPolicy.offline, let url = URL(string: "https://qaztrail.kz/v1/pro/status") else { return }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let answer = try? JSONDecoder().decode(ModeAnswer.self, from: data) else { return }
        paidMode = answer.paid
        UserDefaults.standard.set(answer.paid, forKey: Self.paidModeKey)
    }

    private init() {
        listener = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else { return }
                guard case .verified(let transaction) = result,
                      Self.ids.contains(transaction.productID) else { continue }
                await self.refresh()
                await transaction.finish()
            }
        }
    }

    func refresh() async {
        Task { await refreshPaidMode() }
        generation += 1
        let ticket = generation
        var latest: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.ids.contains(transaction.productID),
                  transaction.productType == .autoRenewable,
                  transaction.revocationDate == nil, !transaction.isUpgraded,
                  let end = transaction.expirationDate, end > Date() else { continue }
            if latest == nil || end > latest! { latest = end }
        }
        guard ticket == generation else { return }
        activeUntil = latest
        checked = true
        expiry?.cancel()
        if let latest {
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(max(1, latest.timeIntervalSinceNow))) } catch { return }
                await self?.refresh()
            }
        }
    }

    func loadProducts() async {
        guard !busy else { return }
        guard !HuntNetworkPolicy.offline else { message = "Отключите строгий офлайн-режим для покупок."; return }
        busy = true; defer { busy = false }
        do {
            let found = try await Product.products(for: Self.ids)
            products = found.filter { product in
                guard product.type == .autoRenewable, let period = product.subscription?.subscriptionPeriod,
                      period.value == 1 else { return false }
                return (product.id == Self.monthlyID && period.unit == .month) ||
                       (product.id == Self.annualID && period.unit == .year)
            }.sorted { $0.id == Self.monthlyID && $1.id != Self.monthlyID }
            message = products.isEmpty ? "Тарифы пока недоступны в App Store." : ""
        } catch { message = "Не удалось получить тарифы: " + error.localizedDescription }
    }

    func buy(_ product: Product) async {
        guard !busy, products.contains(where: { $0.id == product.id }), Self.ids.contains(product.id) else { return }
        guard !HuntNetworkPolicy.offline else { message = "Для покупки отключите строгий офлайн-режим."; return }
        busy = true; defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result,
                      transaction.productID == product.id else { message = "Покупка не подтверждена Apple."; return }
                await refresh()
                await transaction.finish()
                message = subscribed ? "QAZ TRAIL PRO активирован." : "Apple ещё не подтвердила активный доступ."
            case .pending: message = "Покупка ожидает подтверждения."
            case .userCancelled: message = "Покупка отменена."
            @unknown default: message = "Неизвестный результат покупки."
            }
        } catch { message = "Покупка: " + error.localizedDescription }
    }

    func restore() async {
        guard !busy else { return }
        guard !HuntNetworkPolicy.offline else { message = "Для восстановления отключите строгий офлайн-режим."; return }
        busy = true; defer { busy = false }
        do {
            try await AppStore.sync()
            await refresh()
            message = subscribed ? "Подписка восстановлена." : "Активная подписка не найдена."
        } catch { message = "Восстановление: " + error.localizedDescription }
    }
}

struct SubscriptionScreen: View {
    @ObservedObject private var store = SubscriptionStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("QAZ TRAIL PRO").font(.largeTitle.bold())
                    Text(store.subscribed ? "Подписка активна" : store.paidMode ? "Больше возможностей в поле" : "Сейчас все функции PRO открыты бесплатно").font(.headline)
                    if let date = store.activeUntil, store.subscribed {
                        Text("Доступ подтверждён до " + date.formatted(date: .long, time: .omitted))
                    }
                    Label("Спутник, гибрид и топография онлайн", systemImage: "map")
                    Label("Загрузка новых спутниковых, растровых и векторных карт", systemImage: "arrow.down.circle")
                    Label("Полевой компьютер: темп, набор высоты, оценка возврата и запас светлого времени", systemImage: "gauge.with.dots.needle.50percent")
                    Text("Бесплатно: обычная карта, GPS, компас, метки, треки, возврат, базовая погода, охотугодья и SOS. Ранее сохранённые карты остаются доступны без подписки.").font(.subheadline)
                    ForEach(store.products, id: \.id) { product in
                        Button {
                            Task { await store.buy(product) }
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(product.id == SubscriptionStore.monthlyID ? "PRO на месяц" : "PRO на год").font(.headline)
                                Text(product.displayPrice + (product.id == SubscriptionStore.monthlyID ? " / месяц" : " / год")).font(.title2.bold())
                                Text("Автоматическое продление").font(.caption)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        }.buttonStyle(HuntProminentButtonStyle()).disabled(store.busy)
                    }
                    if store.products.isEmpty {
                        Button("Загрузить тарифы App Store") { Task { await store.loadProducts() } }.disabled(store.busy)
                    }
                    if store.busy { ProgressView() }
                    if !store.message.isEmpty { Text(store.message).font(.caption) }
                    Text("Оплата через Apple. Подписка продлевается автоматически, пока её не отмените в настройках Apple ID. Стоимость и доступное пробное предложение подтверждает App Store перед оплатой.").font(.caption)
                    Button("Восстановить покупки") { Task { await store.restore() } }.disabled(store.busy)
                    Button("Управлять подпиской") { managing = true }
                    Link("Условия использования (Apple EULA)", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Link("Политика конфиденциальности", destination: URL(string: "https://qaztrail.kz/privacy.html")!)
                    Button("Продолжить бесплатно") { dismiss() }
                }.padding(22)
            }
            .navigationTitle("Подписка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
            .manageSubscriptionsSheet(isPresented: $managing)
            .task { await store.refresh(); await store.loadProducts() }
        }
    }
}
