import Foundation
import Synchronization
import Testing
@testable import OpenSketcherCore

/// A scripted App Store.
final class FakeProStore: ProStore {
    struct State {
        var entitled = false
        var familyShared = false
        var price: String? = "$4.99"
        var purchaseResult: Result<PurchaseOutcome, PurchaseError> = .success(.purchased)
        var restoreError: PurchaseError?
        /// What the entitlement becomes after a successful restore.
        var entitledAfterRestore: Bool?
        var purchaseCalls = 0
        var restoreCalls = 0
    }

    private let state = Mutex(State())
    private let changes: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init(entitled: Bool = false) {
        (changes, continuation) = AsyncStream.makeStream(of: Void.self)
        state.withLock { $0.entitled = entitled }
    }

    func update(_ change: @Sendable (inout State) -> Void) { state.withLock { change(&$0) } }
    var snapshot: State { state.withLock { $0 } }

    /// Something happened outside the app: an approval, a refund, a revocation.
    func announceChange(entitled: Bool, familyShared: Bool = false) {
        state.withLock {
            $0.entitled = entitled
            $0.familyShared = familyShared
        }
        continuation.yield()
    }

    func entitlement() async -> ProEntitlement? {
        state.withLock { $0.entitled ? ($0.familyShared ? .familyShared : .purchased) : nil }
    }
    func displayPrice() async -> String? { state.withLock { $0.price } }

    func purchase() async throws -> PurchaseOutcome {
        try state.withLock { state in
            state.purchaseCalls += 1
            let outcome = try state.purchaseResult.get()
            if outcome == .purchased { state.entitled = true }
            return outcome
        }
    }

    func restore() async throws {
        try state.withLock { state in
            state.restoreCalls += 1
            if let error = state.restoreError { throw error }
            if let entitled = state.entitledAfterRestore { state.entitled = entitled }
        }
    }

    func entitlementChanges() -> AsyncStream<Void> { changes }
}

@MainActor
private func waitUntil(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<400 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
@Suite struct EntitlementsTests {
    @Test func theProductIdentifierIsTheSpecs() {
        #expect(Entitlements.productID == "pro.lifetime")
        #expect(StoreKitProStore().productID == "pro.lifetime")
    }

    @Test func startsFreeAndLearnsTheTruthFromTheStore() async {
        let store = FakeProStore(entitled: true)
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        #expect(!entitlements.isPro && entitlements.displayPrice == nil)
        entitlements.start()
        entitlements.start() // harmless twice
        await waitUntil { entitlements.isPro && entitlements.displayPrice != nil }
        #expect(entitlements.isPro && entitlements.displayPrice == "$4.99")
        entitlements.stop()
    }

    @Test func purchaseUnlocksPro() async {
        let store = FakeProStore()
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        await entitlements.purchase()
        #expect(entitlements.isPro && !entitlements.isPurchasePending)
        #expect(entitlements.activity == .idle && entitlements.lastError == nil)
        // Already Pro: a second tap does not buy again.
        await entitlements.purchase()
        #expect(store.snapshot.purchaseCalls == 1)
    }

    @Test func aPurchaseIsNotFamilyShared() async {
        let entitlements = Entitlements(store: FakeProStore(), defaults: TestDefaults.make())
        #expect(!entitlements.isFamilyShared)
        await entitlements.purchase()
        #expect(entitlements.isPro && !entitlements.isFamilyShared)
    }

    @Test func familySharingIsReportedAndClearedWhenProIsLost() async {
        let store = FakeProStore()
        store.update { $0.entitled = true; $0.familyShared = true }
        let defaults = TestDefaults.make()
        let entitlements = Entitlements(store: store, defaults: defaults)
        entitlements.start()
        await waitUntil { entitlements.isPro }
        #expect(entitlements.isPro && entitlements.isFamilyShared)
        // Only "is Pro" is remembered; ownership waits for the App Store's answer.
        let relaunched = Entitlements(store: store, defaults: defaults)
        #expect(relaunched.isPro && !relaunched.isFamilyShared)
        await relaunched.refresh()
        #expect(relaunched.isFamilyShared)

        // The family organiser stops sharing, or the purchase is refunded.
        var revocations = 0
        entitlements.onRevocation { revocations += 1 }
        store.announceChange(entitled: false, familyShared: true)
        await waitUntil { !entitlements.isPro }
        #expect(!entitlements.isPro && !entitlements.isFamilyShared && revocations == 1)

        // Buying it oneself afterwards is a plain purchase.
        store.announceChange(entitled: true, familyShared: false)
        await waitUntil { entitlements.isPro }
        #expect(entitlements.isPro && !entitlements.isFamilyShared)
        entitlements.stop()
    }

    @Test func askToBuyShowsPendingUntilApprovalArrives() async {
        let store = FakeProStore()
        store.update { $0.purchaseResult = .success(.pending) }
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        entitlements.start()
        await entitlements.purchase()
        #expect(entitlements.isPurchasePending && !entitlements.isPro)

        store.announceChange(entitled: true) // the approval, via Transaction.updates
        await waitUntil { entitlements.isPro }
        #expect(entitlements.isPro && !entitlements.isPurchasePending)
        entitlements.stop()
    }

    @Test func cancellingIsQuiet() async {
        let store = FakeProStore()
        store.update { $0.purchaseResult = .success(.cancelled) }
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        await entitlements.purchase()
        #expect(!entitlements.isPro && !entitlements.isPurchasePending && entitlements.lastError == nil)
    }

    @Test func aFailedPurchaseIsRecordedWithoutUnlocking() async {
        let store = FakeProStore()
        store.update { $0.purchaseResult = .failure(.productUnavailable) }
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        await entitlements.purchase()
        #expect(!entitlements.isPro && entitlements.lastError == .productUnavailable)
        // Trying again clears the old note.
        store.update { $0.purchaseResult = .success(.cancelled) }
        await entitlements.purchase()
        #expect(entitlements.lastError == nil)
    }

    @Test func restoreBringsBackAnEarlierPurchase() async {
        let store = FakeProStore()
        store.update { $0.entitledAfterRestore = true }
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        await entitlements.restore()
        #expect(entitlements.isPro && store.snapshot.restoreCalls == 1 && entitlements.lastError == nil)
    }

    @Test func restoreWithNothingToRestoreStaysFree() async {
        let store = FakeProStore()
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        await entitlements.restore()
        #expect(!entitlements.isPro && entitlements.lastError == nil)
        store.update { $0.restoreError = .restoreFailed }
        await entitlements.restore()
        #expect(!entitlements.isPro && entitlements.lastError == .restoreFailed)
    }

    @Test func revocationRemovesProAndRunsTheHandlers() async {
        let store = FakeProStore(entitled: true)
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        var revocations = 0
        entitlements.onRevocation { revocations += 1 }
        entitlements.start()
        await waitUntil { entitlements.isPro }
        #expect(revocations == 0)

        store.announceChange(entitled: false) // a refund, via Transaction.updates
        await waitUntil { !entitlements.isPro }
        #expect(!entitlements.isPro && revocations == 1)
        // Staying free is not another revocation.
        await entitlements.refresh()
        #expect(revocations == 1)
        entitlements.stop()
    }

    @Test func theLastAnswerIsRememberedForTheNextLaunch() async {
        let defaults = TestDefaults.make()
        let store = FakeProStore()
        await Entitlements(store: store, defaults: defaults).purchase()
        // Next launch: Pro at once, before the App Store has answered.
        let relaunched = Entitlements(store: store, defaults: defaults)
        #expect(relaunched.isPro)
        // A refund that happened while the app was closed is caught by the first check.
        store.update { $0.entitled = false }
        var revoked = false
        relaunched.onRevocation { revoked = true }
        await relaunched.refresh()
        #expect(!relaunched.isPro && revoked)
        #expect(!Entitlements(store: store, defaults: defaults).isPro)
    }
}

@MainActor
@Suite struct ProPreferencesTests {
    private let icons = ["Blueprint", "Sunset", "Crayon"]

    private func make(
        pro: Bool, on: [FeatureFlag] = [], off: [FeatureFlag] = [], defaults: UserDefaults = TestDefaults.make()
    ) async -> (ProPreferences, Entitlements, FakeProStore) {
        let store = FakeProStore(entitled: pro)
        let entitlements = Entitlements(store: store, defaults: TestDefaults.make())
        await entitlements.refresh()
        let preferences = ProPreferences(
            entitlements: entitlements, flags: TestFlags.make(on: on, off: off), store: defaults,
            alternateIconNames: icons
        )
        return (preferences, entitlements, store)
    }

    @Test func theRuleInOnePlace() {
        typealias P = ProPreferences
        for setting in AppearanceSetting.allCases {
            // Free users: light when locked, the system when the lock is off — their setting never counts.
            #expect(P.resolve(setting: setting, isPro: false, lockEnabled: true) == .light)
            #expect(P.resolve(setting: setting, isPro: false, lockEnabled: false) == .followSystem)
        }
        for lock in [true, false] {
            #expect(P.resolve(setting: .system, isPro: true, lockEnabled: lock) == .followSystem)
            #expect(P.resolve(setting: .light, isPro: true, lockEnabled: lock) == .light)
            #expect(P.resolve(setting: .dark, isPro: true, lockEnabled: lock) == .dark)
        }
    }

    @Test func freeUsersAreLockedToLightWhenTheLockFlagIsOn() async {
        let (preferences, _, _) = await make(pro: false, on: [.appearanceLock])
        #expect(preferences.resolvedAppearance == .light)
        #expect(!preferences.canChooseAppearance)
        preferences.setAppearance(.dark) // ignored
        #expect(preferences.appearanceSetting == .system && preferences.resolvedAppearance == .light)
    }

    @Test func everyoneFollowsTheSystemWhenTheLockFlagIsOff() async {
        let (free, _, _) = await make(pro: false, off: [.appearanceLock])
        #expect(free.resolvedAppearance == .followSystem)
        let (pro, _, _) = await make(pro: true, off: [.appearanceLock])
        #expect(pro.resolvedAppearance == .followSystem)
    }

    @Test func proUsersChooseAndTheChoiceIsRemembered() async {
        let defaults = TestDefaults.make()
        let (preferences, _, _) = await make(pro: true, on: [.appearanceLock], defaults: defaults)
        #expect(preferences.canChooseAppearance && preferences.resolvedAppearance == .followSystem)
        preferences.setAppearance(.dark)
        #expect(preferences.resolvedAppearance == .dark)
        preferences.setAppearance(.light)
        #expect(preferences.resolvedAppearance == .light)
        preferences.setAppearance(.dark)
        let (relaunched, _, _) = await make(pro: true, on: [.appearanceLock], defaults: defaults)
        #expect(relaunched.appearanceSetting == .dark && relaunched.resolvedAppearance == .dark)
    }

    @Test func theOfferShowsOnlyWhenThePurchaseFlagIsOnAndTheUserIsFree() async {
        #expect(await make(pro: false, on: [.proPurchase]).0.showsProOffer)
        #expect(await !make(pro: true, on: [.proPurchase]).0.showsProOffer)
        #expect(await !make(pro: false, off: [.proPurchase]).0.showsProOffer)
        // Hiding the offer does not take Pro away from someone who already has it.
        let (owner, _, _) = await make(pro: true, off: [.proPurchase])
        #expect(!owner.showsProOffer && owner.canChooseAppearance)
    }

    @Test func iconsAreForProAndOnlyWhileThePickerFlagIsOn() async {
        let (pro, _, _) = await make(pro: true, on: [.alternateIcons])
        #expect(pro.showsIconPicker && pro.canChooseIcon && pro.activeIconName == nil)
        pro.selectIcon("Sunset")
        #expect(pro.selectedIconName == "Sunset" && pro.activeIconName == "Sunset")
        pro.selectIcon("NotAnIcon") // unknown names are ignored
        #expect(pro.selectedIconName == "Sunset")
        pro.selectIcon(nil)
        #expect(pro.activeIconName == nil)

        let (free, _, _) = await make(pro: false, on: [.alternateIcons])
        #expect(free.showsIconPicker && !free.canChooseIcon)
        free.selectIcon("Sunset")
        #expect(free.selectedIconName == nil)
    }

    @Test func theIconPickerLeavesNoTraceWhenItsFlagIsOff() async {
        let defaults = TestDefaults.make()
        let (on, _, _) = await make(pro: true, on: [.alternateIcons], defaults: defaults)
        on.selectIcon("Crayon")
        let (off, _, _) = await make(pro: true, off: [.alternateIcons], defaults: defaults)
        #expect(!off.showsIconPicker && !off.canChooseIcon)
        // A choice made earlier is not applied while the flag is off.
        #expect(off.activeIconName == nil)
        off.selectIcon("Sunset")
        #expect(off.selectedIconName == "Crayon")
    }

    @Test func revocationReturnsTheAppToLightAndTheStandardIcon() async {
        let defaults = TestDefaults.make()
        let (preferences, entitlements, store) = await make(pro: true, on: [.appearanceLock, .alternateIcons], defaults: defaults)
        preferences.setAppearance(.dark)
        preferences.selectIcon("Blueprint")
        entitlements.start()
        #expect(preferences.resolvedAppearance == .dark && preferences.activeIconName == "Blueprint")

        store.announceChange(entitled: false)
        await waitUntil { !entitlements.isPro }

        #expect(preferences.resolvedAppearance == .light)
        #expect(preferences.activeIconName == nil && preferences.selectedIconName == nil)
        #expect(preferences.appearanceSetting == .system)
        // Buying again starts from the defaults, not the old choices.
        let (again, _, _) = await make(pro: true, on: [.appearanceLock, .alternateIcons], defaults: defaults)
        #expect(again.resolvedAppearance == .followSystem && again.activeIconName == nil)
        entitlements.stop()
    }
}
