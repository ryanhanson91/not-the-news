import Foundation
import Observation
import RevenueCat
import StoreKit

/// Not The News Plus: a monthly or yearly auto-renewing subscription through the App Store.
@MainActor @Observable
final class PlusStore {
    private(set) var products: [Product] = []
    private(set) var isPlus = false
    private(set) var busy = false
    var message: String?
    private var updates: Task<Void, Never>?

    init() {
        isPlus = UserDefaults.standard.bool(forKey: "ntn.plus.cached")
        updates = Task { [weak self] in
            for await r in Transaction.updates {
                if case .verified(let t) = r {
                    if AppConfig.plusProducts.contains(t.productID) { Self.recordForRevenueCat(.success(r)) }
                    await t.finish()
                }
                await self?.refreshEntitlement()
            }
        }
        Task { await load() }
    }

    func load() async {
        do { products = try await Product.products(for: AppConfig.plusProducts).sorted { $0.price < $1.price } }
        catch { products = [] }
        await refreshEntitlement()
    }

    func refreshEntitlement() async {
        var on = false
        for await r in Transaction.currentEntitlements {
            if case .verified(let t) = r, AppConfig.plusProducts.contains(t.productID), t.revocationDate == nil {
                if let e = t.expirationDate, e < Date() { continue }
                on = true
            }
        }
        isPlus = on
        UserDefaults.standard.set(on, forKey: "ntn.plus.cached")
    }

    func buy(_ p: Product) async {
        busy = true; defer { busy = false }
        do {
            switch try await p.purchase() {
            case .success(let r):
                if case .verified(let t) = r { Self.recordForRevenueCat(.success(r)); await t.finish(); message = "Welcome to Plus." }
                await refreshEntitlement()
            case .pending: message = "Your purchase is waiting for approval."
            case .userCancelled: break
            @unknown default: break
            }
        } catch { message = "The purchase didn’t go through. You weren’t charged." }
    }

    /// RevenueCat only records the purchase. StoreKit still decides whether Plus is on.
    private static func recordForRevenueCat(_ result: StoreKit.Product.PurchaseResult) {
        Task.detached {
            do { _ = try await RevenueCat.Purchases.shared.recordPurchase(result) }
            catch { NSLog("RevenueCat could not record the purchase: %@", error.localizedDescription) }
        }
    }

    func restore() async {
        busy = true; defer { busy = false }
        do { try await AppStore.sync(); Task.detached { _ = try? await RevenueCat.Purchases.shared.syncPurchases() }; await refreshEntitlement(); message = isPlus ? "Plus is active on this device." : "No Plus subscription was found for this Apple ID." }
        catch { message = "Couldn’t reach the App Store. Try again." }
    }
}
