import StoreKit

/// `ProStore` backed by StoreKit 2. Entitlement is read on device from
/// `Transaction.currentEntitlements`; there is no receipt server (SPEC §7).
public struct StoreKitProStore: ProStore {
    public let productID: String

    public init(productID: String = Entitlements.productID) {
        self.productID = productID
    }

    public func entitlement() async -> ProEntitlement? {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == productID, transaction.revocationDate == nil {
                return transaction.ownershipType == .familyShared ? .familyShared : .purchased
            }
        }
        return nil
    }

    public func displayPrice() async -> String? {
        try? await product().displayPrice
    }

    public func purchase() async throws -> PurchaseOutcome {
        let product = try await product()
        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch {
            throw PurchaseError.purchaseFailed
        }
        switch result {
        case .success(.verified(let transaction)):
            await transaction.finish()
            return .purchased
        case .success(.unverified):
            throw PurchaseError.unverified
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            throw PurchaseError.purchaseFailed
        }
    }

    public func restore() async throws {
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            throw PurchaseError.restoreFailed
        }
    }

    public func entitlementChanges() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await update in Transaction.updates {
                    if case .verified(let transaction) = update { await transaction.finish() }
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func product() async throws -> Product {
        guard let product = try? await Product.products(for: [productID]).first else {
            throw PurchaseError.productUnavailable
        }
        return product
    }
}
