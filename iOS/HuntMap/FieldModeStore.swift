import SwiftUI
import StoreKit

enum FieldProfile: String, CaseIterable, Identifiable {
    case classic, expedition, minimal, hunter, offroad, altitude, night, control
    var id: String { rawValue }
    var productID: String { "qaztrail.field." + rawValue }
    var title: String {
        switch self {
        case .classic: "Classic PRO"
        case .expedition: "Expedition PRO"
        case .minimal: "Minimal PRO"
        case .hunter: "Hunter PRO"
        case .offroad: "Offroad 4×4 PRO"
        case .altitude: "Altitude PRO"
        case .night: "Night PRO"
        case .control: "Control PRO"
        }
    }
    var symbol: String {
        switch self {
        case .classic: "location.north.circle"
        case .expedition: "scope"
        case .minimal: "map"
        case .hunter: "binoculars"
        case .offroad: "car"
        case .altitude: "mountain.2"
        case .night: "moon"
        case .control: "square.grid.2x2"
        }
    }
}

@MainActor final class FieldModeStore: ObservableObject {
    static let bundleID = "qaztrail.field.all"
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var owned: Set<String> = []
    @Published var message = ""
    @Published private(set) var busy = false
    private var listener: Task<Void, Never>?
    init() {
        listener = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result,
                   Self.ids.contains(transaction.productID) {
                    await self.refresh()
                    await transaction.finish()
                }
            }
        }
    }
    deinit { listener?.cancel() }
    static var ids: Set<String> { Set(FieldProfile.allCases.map(\.productID) + [bundleID]) }
    func allows(_ profile: FieldProfile) -> Bool {
        owned.contains(profile.productID) || owned.contains(Self.bundleID)
    }
    func refresh() async {
        var result = Set<String>()
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.revocationDate == nil, Self.ids.contains(transaction.productID) {
                result.insert(transaction.productID)
            }
        }
        owned = result
    }
    func load() async {
        await refresh()
        do {
            let list = try await Product.products(for: Self.ids)
            products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
            if list.isEmpty { message = "Товары пока недоступны в App Store" }
        } catch { message = error.localizedDescription }
    }
    func buy(_ id: String) async {
        guard !busy, let product = products[id] else { return }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else {
                    message = "Не удалось проверить покупку"; return
                }
                await refresh()
                await transaction.finish()
            case .pending: message = "Ожидается подтверждение покупки"
            case .userCancelled: break
            @unknown default: break
            }
        } catch { message = error.localizedDescription }
    }
    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await AppStore.sync(); await refresh() }
        catch { message = error.localizedDescription }
    }
}

struct FieldProfileShop: View {
    @ObservedObject var store: FieldModeStore
    let onSelect: (FieldProfile?) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Button("Базовый режим · Бесплатно") { onSelect(nil); dismiss() }
                ForEach(FieldProfile.allCases) { profile in
                    HStack {
                        Label(profile.title, systemImage: profile.symbol)
                        Spacer()
                        if store.allows(profile) {
                            Button("Выбрать") { onSelect(profile); dismiss() }.buttonStyle(.bordered)
                        } else {
                            Button(store.products[profile.productID]?.displayPrice ?? "Недоступно") {
                                Task { await store.buy(profile.productID) }
                            }.buttonStyle(.borderedProminent).disabled(store.busy || store.products[profile.productID] == nil)
                        }
                    }
                }
                if !store.owned.contains(FieldModeStore.bundleID) {
                    Button("Все режимы · " + (store.products[FieldModeStore.bundleID]?.displayPrice ?? "Недоступно")) {
                        Task { await store.buy(FieldModeStore.bundleID) }
                    }.disabled(store.busy || store.products[FieldModeStore.bundleID] == nil)
                }
                Button("Восстановить покупки") { Task { await store.restore() } }.disabled(store.busy)
                if !store.message.isEmpty { Text(store.message).font(.caption) }
            }.navigationTitle("Полевые режимы").task { await store.load() }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
        }
    }
}
