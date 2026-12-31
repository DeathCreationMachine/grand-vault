import Foundation
import StoreKit

/// StoreKit 2: Remove Ads one-time today; Grand Vault Pro
/// ($2.99/mo · $19.99/yr) paywall shape ready but NOT for sale
/// until its products exist in App Store Connect. While StoreKit
/// returns no Pro product, `proAvailable` is false and the paywall
/// CTA stays disabled ("Coming soon") — never a fake purchase.
/// Pro benefits when live: no ads, unlimited couch challenges
/// history/stats, collection themes. Core scanning stays free —
/// gating scans would hurt the core loop and AI cost is capped
/// server-side, so Pro never sells scan power or garage value.
@MainActor
final class MonetizationManager: ObservableObject {
    @Published private(set) var product: Product?
    @Published private(set) var proMonthly: Product?
    @Published private(set) var proYearly: Product?
    @Published private(set) var isPro = false
    @Published private(set) var adsRemoved = false

    /// True only when ASC actually returns a Pro product.
    var proAvailable: Bool { proMonthly != nil || proYearly != nil }
    var proMonthlyPriceText: String {
        proMonthly?.displayPrice ?? AppConfig.proMonthlyFallbackPrice
    }
    var proYearlyPriceText: String {
        proYearly?.displayPrice ?? AppConfig.proYearlyFallbackPrice
    }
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
            let products = try await Product.products(for: [
                AppConfig.removeAdsProductID,
                AppConfig.proMonthlyProductID,
                AppConfig.proYearlyProductID])
            product = products.first { $0.id == AppConfig.removeAdsProductID }
            proMonthly = products.first { $0.id == AppConfig.proMonthlyProductID }
            proYearly = products.first { $0.id == AppConfig.proYearlyProductID }
        } catch {
            // Keep the fallback price; purchase retries the load.
        }
    }

    func refreshEntitlements() async {
        var owned = false
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.revocationDate == nil {
                if transaction.productID == AppConfig.removeAdsProductID {
                    owned = true
                }
                if transaction.productID == AppConfig.proMonthlyProductID
                    || transaction.productID == AppConfig.proYearlyProductID {
                    pro = true
                }
            }
        }
        isPro = pro
        adsRemoved = owned || pro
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

    func purchasePro(yearly: Bool) async {
        if !proAvailable { await loadProduct() }
        guard let plan = yearly ? proYearly : proMonthly else {
            message = tr("Grand Vault Pro is coming soon — it is not for sale yet.")
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await plan.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    message = tr("Welcome to Grand Vault Pro. Ads are off.")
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
            message = (adsRemoved || isPro)
                ? tr("Purchases restored. Ads are off.")
                : tr("No previous purchases found for this Apple Account.")
        } catch {
            message = tr("Restore failed. Try again in a moment.")
        }
    }
}
