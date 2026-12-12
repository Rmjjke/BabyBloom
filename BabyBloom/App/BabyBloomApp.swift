import SwiftUI
import SwiftData

@main
struct BabyBloomApp: App {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    // Branded splash plays on every cold launch (not persisted). E2E flows
    // launch with `-BBSkipSplash true` to skip its ~5s; iOS folds launch
    // arguments into UserDefaults' argument domain, which is also how those
    // flows drive `hasCompletedOnboarding`, `appLanguage` and `appAppearance`
    // — those need no hook because @AppStorage already reads that domain.
    @State private var showingSplash = !UserDefaults.standard.bool(forKey: "BBSkipSplash")
    /// A widget tap that arrived before `MainTabView` was on screen (the
    /// splash of a cold launch). Held here and handed over when the tabs appear.
    @State private var pendingDeepLink: DeepLink.Destination?
    @AppStorage("appLanguage") private var appLanguage = LocalizationManager.deviceDefault
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue

    @Environment(\.scenePhase) private var scenePhase
    @State private var subscriptionManager = SubscriptionManager.shared

    // One container per process, shared with the Live Activity's Stop intent.
    var sharedModelContainer: ModelContainer { SharedStore.container }

    init() {
        // Before anything reads the language: a choice made in iOS Settings
        // since the last launch (which relaunched the app) becomes the stored
        // one, so `appLanguage` below already reads it.
        _ = LocalizationManager.adoptPerAppLanguageChange()
        // The widget gets no launch arguments: it reads this launch's flags
        // and pinned clock from the App Group, written before any timeline
        // reload this launch can trigger.
        ReleaseFlag.mirrorAll()
        AppClock.mirrorPin()
        // The manager starts from the App Group, which the widget needs; the
        // app's truth is the picker's value. Handed over before the first view:
        // a launch that skips the splash would otherwise draw its first screen
        // in one language and format its dates in another.
        LocalizationManager.shared.setLanguage(
            UserDefaults.standard.string(forKey: LocalizationManager.languageKey) ?? LocalizationManager.deviceDefault)
        // The requests pending from before the relaunch still read the old
        // one, whether the change came from the app's page in Settings or
        // from the phone's language.
        NotificationManager.shared.rewordIfLanguageMoved()
        // Before launching finishes, or the tap that launched the app is lost.
        NotificationLaunch.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if showingSplash {
                    SplashView {
                        withAnimation(.easeInOut(duration: 0.4)) {
                            showingSplash = false
                        }
                    }
                } else if hasCompletedOnboarding {
                    MainTabView(pendingDestination: $pendingDeepLink)
                } else {
                    // No permission request here any more: onboarding asks on
                    // its own notifications page, where the ask is motivated.
                    // Firing it from this closure put the system dialog on top
                    // of the Dashboard the instant onboarding ended.
                    OnboardingView(onComplete: {
                        // The line the offer rule counts the app's own days from.
                        OnboardingEnd.record(now: AppClock.now)
                        // Only a parent who updated is asked to check the schedule.
                        SleepPlanDeviceSettings().markScheduleCheckDone()
                        hasCompletedOnboarding = true
                    })
                }
            }
            .id(appLanguage)
            // Every DatePicker (and any date SwiftUI formats itself) speaks the
            // APP language, not the device region: a ru app on an en_US phone
            // showed «2 Nov 2026». Set at the root so sheets inherit it.
            .appLanguageEnvironment(LocalizationManager.environmentLanguage(for: appLanguage))
            // At the root, not on MainTabView: a cold launch shows the splash
            // for ~5 s, and a URL delivered while no view listens is dropped.
            // Before onboarding is done a link just opens onboarding, so it is
            // not kept for later either.
            .onOpenURL { url in
                guard hasCompletedOnboarding,
                      let destination = DeepLink.destination(from: url) else { return }
                pendingDeepLink = destination
            }
            // Applied at the root so the splash, onboarding and main UI all
            // follow the same choice. Must not be re-declared further down the
            // tree: an inner `.preferredColorScheme(nil)` would win and cancel
            // the user's pick.
            .preferredColorScheme(AppAppearance.from(appAppearance).colorScheme)
            // Dynamic Type: allow growth up to AX2 (a sensible ceiling for now —
            // full AX5 would demand deeper per-screen relayout). Below this, the
            // scaled Typography and growth-safe layouts do the work.
            // The ceiling comes from BBTheme so this modifier and the font cap in
            // `Typography.scaledPointSize` are the same number. This modifier alone
            // only ever set the environment; it never constrained the fonts.
            .dynamicTypeSize(...BBTheme.Typography.maxDynamicTypeSize)
            .environment(subscriptionManager)
            // At the ROOT, not on a screen: entitlement follows the Apple ID,
            // so a subscriber's cold launch must resolve it before they touch
            // anything gated. Idempotent with the per-screen refreshes;
            // Transaction.updates only covers NEW transactions, never the
            // entitlements an install starts with.
            .task { await subscriptionManager.refreshEntitlements() }
            // The former-subscriber mark the offer pace and the weekly charts'
            // reason line read; written here so it never waits for Home.
            .onChange(of: subscriptionManager.hasResolvedEntitlements && subscriptionManager.isPremium,
                      initial: true) { _, premium in
                OfferService.shared.noteAccount(isPremium: premium, resolved: premium)
            }
            .onAppear {
                // Starts the review prompt's three-day clock; written once.
                ReviewPromptService.shared.recordFirstLaunchIfNeeded()
                // Before the seed, which may create a baby: the cohort is the
                // install's state at its first launch with offers, written once.
                OfferCohort.recordIfNeeded(onboardingCompleted: hasCompletedOnboarding, now: AppClock.now)
                // Applies the stored opt-out before anything can be sent; a
                // no-op build (no key, simulator, Debug) constructs no SDK.
                // The counter is how `daily_activity` reads yesterday.
                let context = sharedModelContainer.mainContext
                Analytics.shared.start(hasCompletedOnboarding: hasCompletedOnboarding) { day in
                    DailyActivityCounter.counts(in: context, over: day)
                }
                // Simulator-only, and only when launched with
                // `-BBSeedScenario <name>`. Runs before the adoption pass so
                // the pass sees the seeded data — which is already linked to
                // its Baby, so it finds nothing to adopt.
                SeedScenario.seedIfRequested(in: sharedModelContainer.mainContext)
                #if targetEnvironment(simulator)
                OfferService.shared.applyLaunchLevers()
                SleepPlanDeviceSettings().applyWeekHintLevers(in: sharedModelContainer.mainContext)
                #endif
                // Entries created before they were linked to their Baby still
                // have a nil owner, which makes Baby's cascade rules inert.
                // Runs at most once per install and is a no-op afterwards.
                OrphanedEntryAdoption.runIfNeeded(in: sharedModelContainer.mainContext)
                // After the seed, so a seeded running timer gets its activity
                // and a seeded course its reminder.
                LiveActivitySync.shared.start()
                MedicationReminderSync.shared.start()
                SleepReminderSync.shared.start()
                #if targetEnvironment(simulator)
                // Last: the tap's background path runs against the syncs.
                WidgetSleepTap.applyLaunchLever(in: sharedModelContainer.mainContext)
                #endif
            }
            .onChange(of: appLanguage) { _, newValue in
                LocalizationManager.shared.setLanguage(newValue)
                WidgetRefresh.languageChanged()
                NotificationManager.shared.languageChanged()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                NotificationManager.shared.onAppForegrounded()
                // Catches whatever changed while the app was away, such as a
                // timer that crossed the 8 h line.
                LiveActivitySync.shared.reconcile()
                // Expiry produces NO transaction — a lapsed subscription just
                // drops out of currentEntitlements — so Transaction.updates
                // cannot report it, and an app suspended for days would keep
                // serving premium (or keep a cross-device purchase locked)
                // until the next cold launch. Re-ask on every foregrounding.
                Task { await subscriptionManager.refreshEntitlements() }
                // Yesterday's aggregate goes out on the first foregrounding of
                // a new day; a widget is added on the Home Screen, outside the
                // app, so coming back is also the only moment to notice one.
                Task { await Analytics.shared.appBecameActive() }
            } else if phase == .background {
                NotificationLaunch.shared.sceneMovedToBackground()
                // The Monday notification is planned from what is logged; this
                // pass sees the entries made during the visit.
                NotificationManager.shared.onAppBackgrounded()
            }
        }
        .modelContainer(sharedModelContainer)
    }
}
