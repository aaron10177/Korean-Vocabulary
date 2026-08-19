import Foundation
import StoreKit
import Combine

@MainActor
final class PurchaseManager: ObservableObject {

    static let shared = PurchaseManager()

    @Published private(set) var removeAdsProduct: Product?
    @Published private(set) var adsRemoved = false

    private let removeAdsProductID =
        "com.aarongonzalvoamericapersonalteam.Deureosseo.removeads"

    private var transactionListener: Task<Void, Never>?

    private init() {
        transactionListener = listenForTransactions()

        Task {
            await loadProduct()
            await updatePurchasedStatus()
        }
    }

    deinit {
        transactionListener?.cancel()
    }

    // MARK: - Load Product

    func loadProduct() async {
        do {
            let products = try await Product.products(for: [removeAdsProductID])
            removeAdsProduct = products.first
        } catch {
            print("Failed to load Remove Ads product:", error)
        }
    }

    // MARK: - Purchase

    func purchaseRemoveAds() async {
        guard let product = removeAdsProduct else {
            print("Remove Ads product is not loaded.")
            return
        }

        do {
            let result = try await product.purchase()

            switch result {

            case .success(let verification):
                let transaction = try checkVerified(verification)

                await transaction.finish()
                await updatePurchasedStatus()

            case .pending:
                print("Purchase is pending.")

            case .userCancelled:
                print("Purchase cancelled.")

            @unknown default:
                break
            }

        } catch {
            print("Purchase failed:", error)
        }
    }

    // MARK: - Restore

    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await updatePurchasedStatus()
        } catch {
            print("Restore failed:", error)
        }
    }

    // MARK: - Entitlement Check

    func updatePurchasedStatus() async {
        var ownsRemoveAds = false

        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)

                if transaction.productID == removeAdsProductID {
                    ownsRemoveAds = true
                    break
                }

            } catch {
                print("Unverified transaction:", error)
            }
        }

        adsRemoved = ownsRemoveAds
    }

    // MARK: - Transaction Listener

    private func listenForTransactions() -> Task<Void, Never> {
        Task.detached { [weak self] in

            for await result in Transaction.updates {
                guard let self else { return }

                do {
                    let transaction = try self.checkVerified(result)

                    await transaction.finish()
                    await self.updatePurchasedStatus()

                } catch {
                    print("Transaction verification failed:", error)
                }
            }
        }
    }

    // MARK: - Verification

    nonisolated private func checkVerified<T>(
        _ result: VerificationResult<T>
    ) throws -> T {

        switch result {

        case .verified(let value):
            return value

        case .unverified:
            throw StoreError.failedVerification
        }
    }
}

enum StoreError: Error {
    case failedVerification
}
