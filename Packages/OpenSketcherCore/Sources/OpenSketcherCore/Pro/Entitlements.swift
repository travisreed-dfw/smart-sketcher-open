import Foundation
import Observation

/// The one answer to "is Pro active?" (SPEC §11.1). Views read `isPro` and call
/// `purchase()` / `restore()`; they never query StoreKit themselves.
@MainActor
@Observable
public final class Entitlements {
    /// The non-consumable's product id (SPEC §7).
    public nonisolated static let productID = "pro.lifetime"
    private static let cacheKey = "entitlements.isPro"

    public enum Activity: Equatable, Sendable {
        case idle, purchasing, restoring
    }

    public private(set) var isPro: Bool
    /// Pro comes from a family member through Family Sharing, not from a purchase on
    /// this account. Always false when Pro is not active. Not remembered between
    /// launches: it is false until the App Store has answered.
    public private(set) var isFamilyShared = false
    /// A purchase is waiting for approval (Ask to Buy). Cleared when Pro arrives.
    public private(set) var isPurchasePending = false
    public private(set) var activity = Activity.idle
    /// The price to show on the offer, once known.
    public private(set) var displayPrice: String?
    /// The most recent real failure, for a quiet inline note in Settings. Cancelling
    /// a purchase never sets this.
    public private(set) var lastError: PurchaseError?

    @ObservationIgnored private let store: any ProStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var revocationHandlers: [@MainActor () -> Void] = []
    @ObservationIgnored private var listener: Task<Void, Never>?

    /// Starts from the last known answer so a Pro user's appearance does not flash at
    /// launch; `start()` then asks the App Store for the truth.
    public init(store: any ProStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        isPro = defaults.bool(forKey: Self.cacheKey)
    }

    /// Call once at launch: checks the entitlement and keeps watching for approvals,
    /// refunds and revocations for as long as the app runs.
    public func start() {
        guard listener == nil else { return }
        let changes = store.entitlementChanges()
        listener = Task { [weak self] in
            await self?.refresh()
            await self?.loadPrice()
            for await _ in changes {
                await self?.refresh()
            }
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }

    /// Runs when Pro is lost (refund or revocation) so the app can go back to its
    /// defaults — the light theme and the standard icon.
    public func onRevocation(_ handler: @escaping @MainActor () -> Void) {
        revocationHandlers.append(handler)
    }

    /// Re-reads the entitlement from the App Store.
    public func refresh() async {
        apply(await store.entitlement())
    }

    public func purchase() async {
        guard activity == .idle, !isPro else { return }
        activity = .purchasing
        lastError = nil
        defer { activity = .idle }
        do {
            switch try await store.purchase() {
            case .purchased:
                // Ask rather than assume, so the ownership is right as well.
                apply(await store.entitlement() ?? .purchased)
            case .pending:
                isPurchasePending = true
            case .cancelled:
                break
            }
        } catch {
            lastError = error as? PurchaseError ?? .purchaseFailed
        }
    }

    public func restore() async {
        guard activity == .idle else { return }
        activity = .restoring
        lastError = nil
        defer { activity = .idle }
        do {
            try await store.restore()
            await refresh()
        } catch {
            lastError = error as? PurchaseError ?? .restoreFailed
        }
    }

    private func loadPrice() async {
        displayPrice = await store.displayPrice()
    }

    private func apply(_ entitlement: ProEntitlement?) {
        let wasPro = isPro
        isPro = entitlement != nil
        isFamilyShared = entitlement == .familyShared
        defaults.set(isPro, forKey: Self.cacheKey)
        if isPro { isPurchasePending = false }
        if wasPro && !isPro { revocationHandlers.forEach { $0() } }
    }
}
