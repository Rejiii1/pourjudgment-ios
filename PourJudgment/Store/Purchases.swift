import Foundation
import StoreKit

/// Group-size pricing. Up to 4 tasters is free. "Up to 12" is a one-time unlock
/// for the host. A tasting over 12 needs a one-time pass for that event. Guests
/// never pay: the limit lives on the tasting, which the host's purchase raises.
@MainActor
final class Purchases: ObservableObject {
    static let shared = Purchases()

    enum ID {
        static let party = "tasters.upto12"
        static let bigEvent = "tasting.over12"
        static let all = [party, bigEvent]
    }

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var hasParty: Bool
    /// Big-event passes bought but not yet used on a tasting (e.g. after Ask to Buy).
    @Published private(set) var unusedPasses: Int
    @Published var busy = false
    @Published var message: String?

    private var updates: Task<Void, Never>?
    /// Transactions already counted. At launch an unfinished one can arrive through both
    /// Transaction.updates and Transaction.unfinished, and a pass must only count once.
    private var handled: Set<UInt64> = []
    private let defaults = UserDefaults.standard

    private init() {
        hasParty = defaults.bool(forKey: "purchases.party") || Demo.isOn
        unusedPasses = defaults.integer(forKey: "purchases.unusedPasses")
    }

    /// Taster limit for a new tasting I host.
    var defaultCapacity: Int { hasParty ? TastingStore.partyTasters : TastingStore.freeTasters }

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result, applyTo: nil)
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        if let list = try? await Product.products(for: ID.all) {
            products = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }
        var party = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == ID.party, t.revocationDate == nil { party = true }
        }
        // Consumables that finished while the app was closed come through here once.
        for await result in Transaction.unfinished {
            await handle(result, applyTo: nil)
        }
        setParty(party || Demo.isOn)
    }

    func price(_ id: String, fallback: String) -> String { products[id]?.displayPrice ?? fallback }

    /// Buys "up to 12". Returns true when owned afterwards.
    func buyParty() async -> Bool {
        await buy(ID.party, applyTo: nil)
        return hasParty
    }

    /// Buys a big-event pass and applies it to this tasting.
    func buyBigEvent(for tasting: Tasting, persistence: Persistence) async -> Bool {
        if unusedPasses > 0 { return usePass(on: tasting, persistence: persistence) }
        await buy(ID.bigEvent, applyTo: (tasting, persistence))
        return tasting.capacity == 0
    }

    @discardableResult
    func usePass(on tasting: Tasting, persistence: Persistence) -> Bool {
        guard unusedPasses > 0 else { return false }
        setPasses(unusedPasses - 1)
        tasting.capacity = 0
        TastingStore.save(persistence.context)
        return true
    }

    func restore() async {
        busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
        message = hasParty || unusedPasses > 0 ? "Purchases restored." : "No purchases to restore on this Apple Account."
    }

    private func buy(_ id: String, applyTo target: (Tasting, Persistence)?) async {
        if products[id] == nil { await refresh() }
        guard let product = products[id] else {
            message = "The App Store isn't reachable right now. Try again in a moment."
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result): await handle(result, applyTo: target)
            case .pending: message = "Waiting for approval. It'll unlock as soon as it's approved."
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            message = "The purchase didn't go through. You weren't charged."
        }
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>, applyTo target: (Tasting, Persistence)?) async {
        guard case .verified(let t) = result else { return }
        switch t.productID {
        case ID.party:
            setParty(t.revocationDate == nil)
        case ID.bigEvent:
            guard t.revocationDate == nil, handled.insert(t.id).inserted else { break }
            setPasses(unusedPasses + 1)
            if let target { usePass(on: target.0, persistence: target.1) }
        default: break
        }
        await t.finish()
    }

    private func setParty(_ on: Bool) {
        let was = hasParty
        hasParty = on
        defaults.set(on, forKey: "purchases.party")
        if on && !was {
            TastingStore.raiseCapacity(to: TastingStore.partyTasters, hostID: Identity.shared.userID,
                                       context: Persistence.shared.context)
        }
    }

    private func setPasses(_ n: Int) {
        unusedPasses = max(0, n)
        defaults.set(unusedPasses, forKey: "purchases.unusedPasses")
    }
}
