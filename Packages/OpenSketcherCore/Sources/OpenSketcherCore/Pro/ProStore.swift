/// Why a purchase or restore did not complete. Cancelling is not an error.
public enum PurchaseError: Error, Equatable, Sendable {
    /// The product could not be loaded from the App Store.
    case productUnavailable
    /// The App Store's answer failed verification.
    case unverified
    case purchaseFailed
    case restoreFailed
}

public enum PurchaseOutcome: Equatable, Sendable {
    case purchased
    /// Waiting for someone else's approval (Ask to Buy).
    case pending
    case cancelled
}

/// How this device comes to hold Pro.
public enum ProEntitlement: Equatable, Sendable {
    /// Bought with this Apple Account.
    case purchased
    /// Shared by a family member through Family Sharing.
    case familyShared
}

/// The few App Store operations Pro needs. `Entitlements` talks to this, the app
/// supplies `StoreKitProStore`, and tests supply a fake — nothing else touches StoreKit.
public protocol ProStore: Sendable {
    /// The valid, unrevoked Pro entitlement this device currently holds, if any.
    func entitlement() async -> ProEntitlement?
    /// The localised price to show on the offer, if the product can be loaded.
    func displayPrice() async -> String?
    func purchase() async throws -> PurchaseOutcome
    /// Asks the App Store to re-sync purchases (the Restore Purchases button).
    func restore() async throws
    /// Yields whenever a transaction changes outside a purchase made here: an Ask to
    /// Buy approval, a refund, a revocation, a purchase on another device.
    func entitlementChanges() -> AsyncStream<Void>
}
