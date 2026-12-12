import Foundation
import StoreKit

// MARK: - Product IDs
// Must exactly match the identifiers created in App Store Connect.
extension SubscriptionManager {
    static let weeklyID  = "com.nenita.app.premium.weekly"
    static let monthlyID = "com.nenita.app.premium.monthly"
    static let yearlyID  = "com.nenita.app.premium.yearly"
}

// MARK: - Plan comparison
//
// Savings are computed from the prices the App Store actually returns, never
// from constants: a price changed in App Store Connect must move the badge
// with it, or the screen ends up advertising a discount it does not give.
//
// The maths is separated from `Product` so it can be tested without StoreKit.
extension SubscriptionManager {

    /// A subscription's renewal period, reduced to what price comparison needs.
    enum PlanPeriod {
        case day, week, month, year

        /// How many of this period fit in a year. Approximate for days and
        /// weeks by exactly the amount the calendar is untidy — which is fine
        /// here, because the result is rounded to a whole percent.
        nonisolated var perYear: Decimal {
            switch self {
            case .day:   return 365
            case .week:  return 52
            case .month: return 12
            case .year:  return 1
            }
        }

        /// StoreKit's unit, reduced to ours. nil for a unit Apple adds later —
        /// better no badge than a wrong one.
        nonisolated init?(_ unit: Product.SubscriptionPeriod.Unit) {
            switch unit {
            case .day:   self = .day
            case .week:  self = .week
            case .month: self = .month
            case .year:  self = .year
            @unknown default: return nil
            }
        }
    }

    /// What a year of this plan costs, so plans of different lengths compare.
    /// nil for a non-positive period, which no real product has.
    nonisolated static func annualizedPrice(_ price: Decimal, per period: PlanPeriod, count: Int) -> Decimal? {
        guard count > 0 else { return nil }
        return price * period.perYear / Decimal(count)
    }

    /// How much cheaper one plan is than another over a year, as a whole
    /// percent. nil when it is not cheaper — a badge is only ever a saving,
    /// and a negative one would read as a surcharge.
    nonisolated static func savingsPercent(
        of price: Decimal, per period: PlanPeriod, count: Int,
        comparedTo basePrice: Decimal, per basePeriod: PlanPeriod, count baseCount: Int
    ) -> Int? {
        guard let annual = annualizedPrice(price, per: period, count: count),
              let baseAnnual = annualizedPrice(basePrice, per: basePeriod, count: baseCount),
              baseAnnual > 0, annual < baseAnnual else { return nil }
        let fraction = (baseAnnual - annual) / baseAnnual
        return Int(NSDecimalNumber(decimal: fraction * 100).doubleValue.rounded())
    }
}

// MARK: - Subscription Manager

@MainActor
@Observable
final class SubscriptionManager {

    static let shared = SubscriptionManager()

    // Products fetched from App Store
    private(set) var weeklyProduct: Product?
    private(set) var monthlyProduct: Product?
    private(set) var yearlyProduct: Product?

    // State

    /// What StoreKit says: a verified, unrevoked auto-renewable entitlement.
    /// The single source of truth for a real purchase — `refreshEntitlements()`
    /// is the only writer.
    private(set) var isEntitled   = false

    /// Whether `refreshEntitlements()` has answered at least once. Until it
    /// has, `isEntitled == false` means "not asked yet", which is
    /// indistinguishable from "not subscribed" — and a host that advances or
    /// sells on that unresolved `false` gets it wrong for exactly the user who
    /// already paid. Anything that BRANCHES on entitlement must wait for this;
    /// anything that merely gates a feature can read `isPremium` directly.
    private(set) var hasResolvedEntitlements = false

    /// Whether this Apple ID can still take the group's free trial. The trial
    /// is granted once per GROUP, not per product, so someone who started a
    /// weekly trial and cancelled gets no second one on the yearly plan —
    /// promising them "7 days free" would be a lie the App Store then refuses
    /// to honour. Refreshed alongside entitlements because the check is async
    /// and a view cannot await one.
    private(set) var isEligibleForIntroOffer = true

    /// What the UI gates on. In every shipped build this is exactly
    /// `isEntitled`; on the simulator it also honours the `-BBForcePremium`
    /// and `-BBEntitlementLapseAfter` launch arguments (see `premium(entitled:force:lapsed:)`).
    ///
    /// Computed rather than stored, and that is the whole point: an override
    /// applied once at init would be silently clobbered, because
    /// `refreshEntitlements()` assigns unconditionally and runs from the app
    /// root's `.task` at every launch — long before Growth is reached.
    var isPremium: Bool {
        #if targetEnvironment(simulator)
        return Self.premium(entitled: isEntitled, force: Self.forcePremiumOverride,
                            lapsed: Self.lapseAfter == nil ? nil : hasLapsed)
        #else
        return isEntitled
        #endif
    }

    /// Whether a Premium part or its lock may be drawn: nil while it is not
    /// known. The store's answer in this process once it has given one;
    /// before it, the last answer this phone received, so a later launch
    /// draws what the last one did instead of nothing. A first launch has
    /// neither and draws neither. `-BBForcePremium` is known at once.
    ///
    /// It decides drawing only, never the history lists' window, a purchase or
    /// the plan's mode, which keeps its own mirror. The Rhythm screen's Days
    /// draws by it: while it is nil they show the free window's dates with
    /// nothing locked, not every date.
    var knownPremium: Bool? {
        if hasResolvedEntitlements { return isPremium }
        #if targetEnvironment(simulator)
        if Self.forcePremiumOverride != nil { return isPremium }
        #endif
        return lastAnswer
    }

    /// The 1.6 parts sold with Premium are drawn: the release is on and
    /// Premium is known to be held.
    var showsRhythmPremium: Bool { ReleaseFlag.rhythm.isOn && knownPremium == true }

    /// The same for a screen that draws a lock in the part's place: false
    /// draws the lock, nil neither. nil with the release off.
    var rhythmPremium: Bool? { ReleaseFlag.rhythm.isOn ? knownPremium : nil }

    /// Local to this phone (never the App Group, never synced): the widget
    /// draws no Premium part.
    static let lastAnswerKey = "bb.premium.lastAnswer"
    private let answers: UserDefaults
    /// Read once at launch; only read until the store answers.
    private let lastAnswer: Bool?

    /// How far back the activity lists may read — `nil` for unlimited.
    ///
    /// The one place the free history window meets the entitlement, so that
    /// the five list surfaces forward a date instead of each re-deriving the
    /// rule from `isPremium`.
    ///
    /// **It fails OPEN while StoreKit has not answered.** Truncating a list on
    /// an unresolved `isEntitled == false` would hide a paying parent's own
    /// records and put a "buy this" row under them — the same mistake that
    /// sold a full "Try 7 days free" to a subscriber on build 9, which is why
    /// `hasResolvedEntitlements` exists. Truncation is a branch on entitlement,
    /// not a plain feature gate, so it waits. The cost of failing open is that
    /// a free user sees an untruncated list for the frame or two before the
    /// local entitlement scan returns; the cost of failing closed is charging
    /// someone twice for what they already own.
    var historyCutoff: Date? {
        guard hasResolvedEntitlements else { return nil }
        return HistoryWindow.cutoff(isPremium: isPremium)
    }

    #if targetEnvironment(simulator)
    /// Simulator-only Premium override for e2e flows, in the same class of
    /// scaffolding as `SeedScenario`.
    ///
    /// Delivered as a LAUNCH ARGUMENT (`-BBForcePremium true`) rather than a
    /// stored default, so it survives Maestro's `clearState` exactly as
    /// `-BBSkipSplash` and `-BBSeedScenario` do.
    ///
    /// Gated on `targetEnvironment(simulator)`, deliberately NOT on `DEBUG`:
    /// `DEBUG` is false in a release-optimized test build, which is still a real
    /// build on a real device, and no shipped binary may carry a path that
    /// hands out a paid entitlement for free. On device this property, its key
    /// and the branch above do not exist at all.
    ///
    /// Why the override is needed: `GrowthView` picks between
    /// `FeedingBreakdownCard` and a `BBLockedCard` that carries the SAME
    /// title string, so without a way to force the paid branch an e2e
    /// assertion on that title passes whether the paid card works or not.
    ///
    /// **Its blast radius is the whole app, not one card.** Everything gated on
    /// `isPremium` opens at once: the gain and trend cards, Export, the paywall
    /// badge — and growth NOTIFICATIONS, because `GrowthView` passes
    /// `store.isPremium` into `NotificationManager.onGrowthDataChanged`, whose
    /// `guard isPremium else { return }` then lets scheduling through. So a
    /// seeded run with this argument schedules notifications a free run would
    /// not. All simulator-only and intended, but do not be surprised by a
    /// notification arriving mid-flow.
    ///
    /// `-BBForcePremium false` is the free state: StoreKit's answer is not
    /// read, so a test entitlement on the simulator stays shut out.
    private static let forcePremiumOverride: Bool? = {
        let raw = UserDefaults.standard.string(forKey: "BBForcePremium")
        guard let raw else { return nil }
        guard let value = ReleaseFlag.resolve(argument: raw, default: false) else {
            fatalError("-BBForcePremium \(raw) is not true or false")
        }
        return value
    }()

    /// `-BBEntitlementLapseAfter <s>`: Premium from launch, free `s` seconds
    /// later, announced through `refreshEntitlements()` as a transaction
    /// update would be, so the plan's mode, its mirror, the reminders and the
    /// widget follow as for a real lapse. Not with `-BBForcePremium`.
    private static let lapseAfter: TimeInterval? = {
        guard let raw = UserDefaults.standard.string(forKey: "BBEntitlementLapseAfter") else { return nil }
        // At least a second, so the launch's own entitled answer comes first.
        guard let seconds = TimeInterval(raw), seconds.isFinite, seconds >= 1 else {
            fatalError("-BBEntitlementLapseAfter \(raw) is not a number of seconds, 1 or more")
        }
        guard forcePremiumOverride == nil else {
            fatalError("-BBEntitlementLapseAfter and -BBForcePremium cannot be used together")
        }
        return seconds
    }()

    /// The lapse lever's moment has passed.
    private var hasLapsed = false

    /// What `isPremium` answers on the simulator: the lapse lever while it is
    /// set (`lapsed` nil without it), else the forced state, else StoreKit's.
    static func premium(entitled: Bool, force: Bool?, lapsed: Bool?) -> Bool {
        if let lapsed { return !lapsed }
        return force ?? entitled
    }

    private func startLapseLever() {
        guard let seconds = Self.lapseAfter else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            hasLapsed = true
            await refreshEntitlements()
        }
    }

    /// Simulator-only test lever (`-BBFailProductsOnce true`): the FIRST
    /// `loadProducts` of the process fails like a real load failure, the retry
    /// succeeds. Launch argument for the same reason as `BBForcePremium`.
    private static let failProductsOnce = UserDefaults.standard.bool(forKey: "BBFailProductsOnce")
    private static var failProductsSpent = false

    private static func consumeFailProductsOnce() -> Bool {
        guard failProductsOnce, !failProductsSpent else { return false }
        failProductsSpent = true
        return true
    }
    #endif

    private(set) var isLoading    = false
    private(set) var purchaseError: String?
    private(set) var purchasePending = false
    private(set) var restoreState: RestoreState?

    /// Whether a purchase or restore went wrong at any point in this process.
    /// Read by the review prompt's calm rule: a parent whose purchase just
    /// failed is not asked for a rating in the same session.
    ///
    /// Sticky, unlike `purchaseError` and `restoreState`, which the next
    /// paywall visit clears — reading those would make the rule a no-op.
    ///
    /// - A user CANCEL is not a failure (`isUserCancellation`): backing out of
    ///   the confirmation sheet is a choice, not an annoyance.
    /// - A restore that finds NOTHING is: a parent who expected a purchase and
    ///   was told there is none is exactly the annoyed parent the rule is for.
    private(set) var transactionFailedThisSession = false

    enum RestoreState {
        case success, nothingFound
    }

    /// `nonisolated(unsafe)` so `deinit` — which is nonisolated, and cannot
    /// touch MainActor state — can cancel it. Safe by construction rather than
    /// by promise: `Task` is `Sendable`, this is assigned exactly once in
    /// `init` and read exactly once in `deinit`, and nothing else ever touches
    /// it. Widen that and the annotation stops being true.
    private nonisolated(unsafe) var transactionListener: Task<Void, Never>?

    /// Not private: the StoreKit tests build a manager per `SKTestSession` so
    /// each case starts from a clean entitlement state. Product code uses
    /// `shared` — the app injects exactly one instance into the environment.
    /// - Parameter answers: where the last answer is kept; the tests pass
    ///   their own, so a case never reads another's.
    init(answers: UserDefaults = .standard) {
        self.answers = answers
        lastAnswer = answers.object(forKey: Self.lastAnswerKey) as? Bool
        transactionListener = listenForTransactions()
        #if targetEnvironment(simulator)
        startLapseLever()
        #endif
    }

    /// Every manager owns a `Transaction.updates` loop, and the tests build one
    /// per `SKTestSession`. Without this, a manager from a finished test keeps
    /// listening and can `finish()` a transaction belonging to the next test's
    /// session — a cross-test failure that would look like flakiness.
    deinit {
        transactionListener?.cancel()
    }

    // MARK: - Public API

    func loadProducts() async {
        isLoading = true
        purchaseError = nil
        defer { isLoading = false }
        do {
            #if targetEnvironment(simulator)
            // Same catch as a real failure, so the retry card renders for real.
            if Self.consumeFailProductsOnce() { throw StoreKitError.networkError(URLError(.notConnectedToInternet)) }
            #endif
            let products = try await Product.products(for: [
                SubscriptionManager.weeklyID,
                SubscriptionManager.monthlyID,
                SubscriptionManager.yearlyID
            ])
            weeklyProduct  = products.first { $0.id == SubscriptionManager.weeklyID }
            monthlyProduct = products.first { $0.id == SubscriptionManager.monthlyID }
            yearlyProduct  = products.first { $0.id == SubscriptionManager.yearlyID }
            await refreshIntroOfferEligibility()
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    func purchase(_ product: Product) async {
        isLoading = true
        purchaseError = nil
        purchasePending = false
        restoreState = nil
        defer { isLoading = false }
        // Each branch reports exactly once, and BEFORE `refreshEntitlements()`:
        // publishing `isEntitled` can end onboarding — and send
        // `onboarding_completed` — while that call is still awaiting the
        // intro-offer lookup, and the funnel has to read the purchase first.
        let plan = AnalyticsEvent.Plan(productID: product.id)
        func report(_ outcome: AnalyticsEvent.PurchaseOutcome) {
            if let plan { Analytics.shared.track(.purchaseResult(plan, outcome)) }
        }
        Analytics.shared.clearPendingPurchases()
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checked(verification)
                report(.success)
                // Safe against the cancellation guard in refreshEntitlements()
                // only because PlanPickerSection calls purchase() from an
                // UNSTRUCTURED Task. Move this into a view's .task and a
                // dismissal would skip both the publish and finish().
                await refreshEntitlements()
                await transaction.finish()
            case .userCancelled:
                // Where "You are currently subscribed" lands when the product
                // is already owned: nothing was bought, yet this Apple ID may
                // well be entitled. Re-read StoreKit so the host acts on the
                // truth instead of on whatever `isEntitled` happened to hold —
                // scanned once before publishing, so the report can tell an
                // subscriber from a parent who backed out.
                report(await Self.scanEntitlement() == true ? .alreadySubscribed : .cancelled)
                await refreshEntitlements()
            case .pending:
                // Ask to Buy / Strong Customer Authentication: the purchase is
                // awaiting external approval. Surface this so the user gets
                // feedback. An approval arrives only via `Transaction.updates`.
                report(.pending)
                if let plan { Analytics.shared.notePendingPurchase(plan) }
                purchasePending = true
            @unknown default:
                report(.failed)
            }
        } catch {
            recordTransactionError(error)
            report(Self.isUserCancellation(error) ? .cancelled : .failed)
            // Same reasoning as `.userCancelled` above — a failed purchase says
            // nothing about what this Apple ID already owns.
            await refreshEntitlements()
        }
    }

    func restorePurchases() async {
        isLoading = true
        purchaseError = nil
        restoreState = nil
        defer { isLoading = false }
        // Whatever a restore finds, an old Ask to Buy marker no longer speaks
        // for anything still to come.
        Analytics.shared.clearPendingPurchases()
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            // `isEntitled`, not `isPremium`: restoring reports what StoreKit
            // actually returned. Identical in every shipped build; on the
            // simulator it keeps the e2e override from faking a restore.
            restoreState = isEntitled ? .success : .nothingFound
            if !isEntitled { transactionFailedThisSession = true }
            Analytics.shared.track(.restoreResult(isEntitled ? .found : .notFound))
        } catch {
            recordTransactionError(error)
            Analytics.shared.track(.restoreResult(Self.isUserCancellation(error) ? .cancelled : .failed))
        }
    }

    /// Both catches route through here, so the cancellation rule lives once.
    /// Internal, not private: it is the unit-test seam — the StoreKit session
    /// tests that could throw these for real skip on a simulator with no local
    /// store binding.
    func recordTransactionError(_ error: Error) {
        // A back-out is the user's choice, not a failure: a red error line
        // under a cancelled sheet reads as the app having broken.
        guard !Self.isUserCancellation(error) else { return }
        purchaseError = error.localizedDescription
        transactionFailedThisSession = true
    }

    /// The two shapes a user's back-out arrives in: `SKError.paymentCancelled`
    /// is what `Product.purchase()` throws when the confirmation sheet is
    /// dismissed (see `SubscriptionPurchaseTests`), `StoreKitError.userCancelled`
    /// what `AppStore.sync()` throws when the sign-in sheet is.
    nonisolated static func isUserCancellation(_ error: Error) -> Bool {
        if let error = error as? SKError, error.code == .paymentCancelled { return true }
        if let error = error as? StoreKitError, case .userCancelled = error { return true }
        return false
    }

    func clearRestoreState() {
        restoreState = nil
    }

    func refreshEntitlements() async {
        guard let active = await Self.scanEntitlement() else { return }
        isEntitled = active
        hasResolvedEntitlements = true
        // Every answer, a lapse included, so the next launch draws as this one.
        answers.set(isPremium, forKey: Self.lastAnswerKey)
        // Every answer, a transaction's included, settles the plan's mode and
        // its mirror; a lapse plans the reminders again by the table.
        SleepPlanModeSync.apply(SleepPlanModeSource.shared.noteEntitlement(isPremium))
        await refreshIntroOfferEligibility()
    }

    /// The StoreKit read behind `refreshEntitlements()`, without publishing.
    /// nil for a cancelled scan: the caller's .task dying with its view
    /// terminates the sequence EARLY and would fall through with `false` —
    /// publishing that asserts "resolved: not subscribed" about a user nobody
    /// finished checking, and `hasResolvedEntitlements` is exactly the flag the
    /// paywalls trust not to lie.
    private static func scanEntitlement() async -> Bool? {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               tx.productType == .autoRenewable,
               tx.revocationDate == nil {
                active = true
                break
            }
        }
        return Task.isCancelled ? nil : active
    }

    /// Asks the App Store whether the group's introductory offer is still
    /// available to this Apple ID. Any of the three products answers for the
    /// whole group, so the first one loaded is enough; with no products loaded
    /// yet the optimistic default stands and the copy corrects itself once
    /// `loadProducts()` returns.
    private func refreshIntroOfferEligibility() async {
        guard let subscription = (yearlyProduct ?? monthlyProduct ?? weeklyProduct)?.subscription else { return }
        isEligibleForIntroOffer = await subscription.isEligibleForIntroOffer
    }

    // MARK: - Private

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let tx) = result else { continue }
                // The only place an approved Ask to Buy ever surfaces. Reported
                // before the entitlement is published, like `purchase(_:)`;
                // the facade answers only for a plan it saw go `.pending`.
                if tx.reason == .purchase, tx.revocationDate == nil {
                    Analytics.shared.resolvePendingPurchase(productID: tx.productID,
                                                            purchaseDate: tx.purchaseDate,
                                                            isOwnPurchase: tx.ownershipType == .purchased)
                }
                await self?.refreshEntitlements()
                await tx.finish()
            }
        }
    }

    private func checked<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified: throw SubscriptionError.verificationFailed
        case .verified(let value): return value
        }
    }
}

enum SubscriptionError: LocalizedError {
    case verificationFailed
    var errorDescription: String? { "premium.error_verification".l }
}
