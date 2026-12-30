import Foundation
import StoreKit

/// StoreKit 2: one purchase only — Remove Ads, one-time.
///
/// Why no subscription: a scanner has nothing recurring to sell yet
/// (no cloud garage tier, no extra scans worth gating — gating
/// scans would hurt the core loop). A fair one-time price to remove
/// the banner + interstitial fits; a subscription can come later
/// if a real recurring benefit exists.
@MainActor
final class MonetizationManager: ObservableObject {
    @Published private(set) var product: Product?
    @Published private(set) var adsRemoved = false
    @Published private(set) var isWorking = false
    @Published var message: String?

    private var transactionTask: Task<Void, Never>?

    var priceText: String {
        product?.displayPrice ?? AppConfig.removeAdsFallbackPrice
    }

    init() {
        transactionTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
        Task {
            await loadProduct()
            await refreshEntitlements()
        }
    }

    func loadProduct() async {
        do {
            product = try await Product.products(
                for: [AppConfig.removeAdsProductID]).first
        } catch {
            // Keep the fallback price; purchase retries the load.
        }
    }

    func refreshEntitlements() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == AppConfig.removeAdsProductID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        adsRemoved = owned
    }

    func purchaseRemoveAds() async {
        if product == nil { await loadProduct() }
        guard let product else {
            message = tr("Remove Ads is not available yet. Try again in a moment.")
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    message = tr("Ads removed. Thanks for supporting Grand Vault.")
                } else {
                    message = tr("Purchase could not be verified.")
                }
            case .userCancelled:
                break
            case .pending:
                message = tr("Purchase is pending approval.")
            @unknown default:
                break
            }
        } catch {
            message = tr("Purchase failed. You have not been charged.")
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await StoreKit.AppStore.sync()
            await refreshEntitlements()
            message = adsRemoved
                ? tr("Purchases restored. Ads are off.")
                : tr("No previous purchases found for this Apple Account.")
        } catch {
            message = tr("Restore failed. Try again in a moment.")
        }
    }
}
