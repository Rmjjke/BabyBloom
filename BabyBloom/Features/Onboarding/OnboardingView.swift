import SwiftUI
import SwiftData

// MARK: - Root

struct OnboardingView: View {
    let onComplete: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var step: OnboardingStep = .welcome
    @State private var babyName = ""
    @State private var birthDate = Date()
    @State private var gender: Baby.Gender = .female
    @State private var feedingType: Baby.FeedingType = .breast
    @State private var growthWeightKg: Double = 3.5
    @State private var growthHeightCm: Double = 50.0
    @State private var growthHeadCm: Double = 34.0
    @State private var growthIncludeHead: Bool = false
    /// The measurements page's opt-out. True by default: most parents have the
    /// discharge record to hand, and defaulting to "unknown" would bury the
    /// question the page exists to ask.
    @State private var knowsBirthMeasurements: Bool = true
    @State private var gestationalWeeks: Double = 34
    @State private var wasBornEarly: Bool = false
    @State private var isCreating = false
    /// The schedule page's times, held until the baby is created on the last
    /// page: `nil` is the age's default, so a time the parent never touched
    /// follows a birth date changed afterwards. `scheduleHeld` is a change
    /// that does not fit yet; it survives Back on purpose, so a parent who
    /// changes the birth date sees the check run again on the same times.
    @State private var schedule = SleepScheduleEdit.Saved()
    @State private var scheduleHeld: [SleepScheduleEdit.Time: Int] = [:]
    /// Read once: the flow must not change shape halfway through.
    private let dayPlanOn: Bool

    /// The app always starts at the welcome page; tests open the flow on any
    /// page to host every page through this same switch.
    init(onComplete: @escaping () -> Void, startingAt first: OnboardingStep = .welcome,
         dayPlanOn: Bool = DayPlanFlag.isOn) {
        self.onComplete = onComplete
        self.dayPlanOn = dayPlanOn
        _step = State(initialValue: first)
    }

    var body: some View {
        ZStack {
            // One ground for the whole flow: the pages slide over it, so the
            // backdrop is continuous instead of restarting per page.
            OnboardingBackground()

            VStack(spacing: 0) {

                // Progress bar — visible only during quiz
                if step.isQuiz {
                    progressBar
                        .padding(.horizontal, BBTheme.Spacing.lg)
                        .padding(.top, 16)
                        .transition(.opacity)
                }

                // Pages
                Group {
                    switch step {
                    case .welcome: WelcomePage(dayPlanOn: dayPlanOn, onStart: next)
                    case .name: NamePage(name: $babyName, onBack: back)
                    case .birth: BirthPage(birthDate: $birthDate, gender: $gender,
                                           gestationalWeeks: $gestationalWeeks,
                                           wasBornEarly: $wasBornEarly,
                                           onBack: back, dayPlanOn: dayPlanOn)
                    case .schedule: SchedulePage(edit: scheduleEdit,
                                                 onSet: { time, minutes in changeSchedule { $0.set(time, to: minutes) } },
                                                 onFix: { bedtime in changeSchedule { $0.applyFix(bedtime: bedtime) } },
                                                 onBack: back)
                    case .feeding: FeedingPage(feedingType: $feedingType, babyName: babyName, onBack: back)
                    case .growth: GrowthPage(weightKg: $growthWeightKg, heightCm: $growthHeightCm,
                                             headCm: $growthHeadCm, includeHead: $growthIncludeHead,
                                             knowsMeasurements: $knowsBirthMeasurements,
                                             onBack: back)
                    case .fact: FactPage(babyName: babyName, birthDate: birthDate,
                                         feedingType: feedingType, dayPlanOn: dayPlanOn, onContinue: next)
                    case .growthShowcase:
                        // The measurements page's opt-out is what nil means
                        // here — see `OnboardingGrowthPreview`. Same expression
                        // as `createAndFinish`'s, and for the same reason: an
                        // invented 3.5 kg must not become a percentile either.
                        GrowthShowcasePage(babyName: babyName, birthDate: birthDate,
                                           gender: gender,
                                           birthWeightKg: knowsBirthMeasurements ? growthWeightKg : nil,
                                           gestationalWeeks: wasBornEarly ? Int(gestationalWeeks) : nil,
                                           onContinue: next)
                    case .notifications: NotificationsPage(babyName: babyName, dayPlanOn: dayPlanOn, onContinue: next)
                    // The last page: its button creates the profile, and the
                    // flag keeps it disabled from the first tap until Home shows.
                    case .widgets: WidgetShowcasePage(babyName: babyName, isFinishing: isCreating,
                                                      dayPlanOn: dayPlanOn, onFinish: createAndFinish)
                    }
                }
                .onboardingPageIdentifier(pageIdentifier)
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal:   .move(edge: .leading).combined(with: .opacity)
                ))
                .id(step)

                // Bottom nav — quiz pages only
                if step.isQuiz {
                    bottomNav
                        .padding(.horizontal, BBTheme.Spacing.lg)
                        .padding(.bottom, 36)
                }
            }
        }
        // Every page change goes through `step`, forward or back, so this is
        // the funnel's single choke point; `initial` reports the welcome page.
        .onChange(of: step, initial: true) { _, page in
            Analytics.shared.track(.onboardingPageViewed(.init(page)))
        }
        // Back to Birth for another date or number of weeks: held times that
        // now fit are kept, and the check runs again.
        .onChange(of: scheduleEdit.ageMonths) { changeSchedule { $0.settle() } }
    }

    // MARK: Progress bar
    private var progressBar: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(BBTheme.Colors.primary.opacity(0.12)).frame(height: 4)
            GeometryReader { geo in
                Capsule()
                    .fill(LinearGradient(colors: [BBTheme.Colors.primary, BBTheme.Colors.accent],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * step.quizProgress(dayPlanOn: dayPlanOn), height: 4)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: step)
            }
        }
        .frame(height: 4)
        .padding(.bottom, 8)
    }

    private var pageIdentifier: String {
        switch step {
        case .welcome: "onboarding.page.welcome"
        case .name: "onboarding.page.name"
        case .birth: "onboarding.page.birth"
        case .schedule: "onboarding.page.schedule"
        case .feeding: "onboarding.page.feeding"
        case .growth: "onboarding.page.growth"
        case .fact: "onboarding.page.fact"
        case .growthShowcase: "onboarding.page.growth_showcase"
        case .notifications: "onboarding.page.notifications"
        case .widgets: "onboarding.page.widgets"
        }
    }

    // MARK: Bottom nav
    private var bottomNav: some View {
        VStack(spacing: BBTheme.Spacing.sm) {
            let button = BBPrimaryButton("button.next".l, icon: "arrow.right") {
                withAnimation(.easeInOut(duration: 0.3)) { next() }
            }
            .accessibilityIdentifier("onboarding.next")
            .disabled(!canAdvance)
            .opacity(canAdvance ? 1 : 0.45)
            // The schedule page's Next says what it waits for; the other
            // pages' stays as it was.
            if step == .schedule {
                button.accessibilityHint("onboarding.plan.a11y_next_hint".l)
            } else {
                button
            }
        }
    }

    private var canAdvance: Bool {
        switch step {
        case .name: !babyName.trimmingCharacters(in: .whitespaces).isEmpty
        case .schedule: Self.scheduleFits(scheduleEdit)
        default: true
        }
    }

    /// Next waits until the times fit: the fit check on the page is its
    /// visible reason. The limits never hold it, as the pickers stay inside them.
    static func scheduleFits(_ edit: SleepScheduleEdit) -> Bool {
        edit.misfit == nil && !edit.isHeld
    }

    private func next() {
        guard let nextStep = step.next(dayPlanOn: dayPlanOn) else { return }
        withAnimation(.easeInOut(duration: 0.3)) { step = nextStep }
    }

    private func back() {
        guard let previousStep = step.previous(dayPlanOn: dayPlanOn) else { return }
        withAnimation(.easeInOut(duration: 0.3)) { step = previousStep }
    }

    // MARK: Schedule

    /// At the corrected age from the birth page's answers, as the profile
    /// will read it once the baby exists.
    private var scheduleEdit: SleepScheduleEdit {
        SleepScheduleEdit(saved: schedule, held: scheduleHeld,
                          ageMonths: SleepUsualTable.correctedAgeMonths(
                              birthDate: birthDate,
                              gestationalWeeks: wasBornEarly ? Int(gestationalWeeks) : nil,
                              now: AppClock.now))
    }

    private func changeSchedule(_ make: (inout SleepScheduleEdit) -> Void) {
        var edit = scheduleEdit
        make(&edit)
        schedule = edit.saved
        scheduleHeld = edit.held
    }

    private func createAndFinish() {
        guard !isCreating else { return }
        isCreating = true
        Analytics.shared.track(.onboardingCompleted(birthMeasurementsKnown: knowsBirthMeasurements))
        let created = OnboardingBabyBuilder.build(
            name: babyName,
            birthDate: birthDate,
            gender: gender,
            feedingType: feedingType,
            measurements: knowsBirthMeasurements
                ? .init(weightKg: growthWeightKg,
                        heightCm: growthHeightCm,
                        headCircumferenceCm: growthIncludeHead ? growthHeadCm : nil)
                : nil,
            gestationalWeeks: wasBornEarly ? Int(gestationalWeeks) : nil,
            schedule: dayPlanOn ? schedule : nil
        )
        modelContext.insert(created.baby)
        // A time the parent set on the schedule page; a default kept is none.
        if dayPlanOn {
            for field in SleepScheduleStore.changedFields(schedule, from: .init()) {
                DayPlanUsage.record(.scheduleChanged(field, .onboarding))
            }
        }
        // Absent when the parent answered "I don't remember" — the app then
        // starts with an empty history, which every growth surface already
        // handles as its ordinary first-run state.
        if let firstEntry = created.firstEntry { modelContext.insert(firstEntry) }
        try? modelContext.save()
        // The widget is already on the home screen for some parents; without
        // this it keeps showing the default name until its own cadence.
        WidgetRefresh.profileChanged()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            onComplete()
        }
    }
}

private extension View {
    /// A container id for one onboarding page; `.contain` keeps the page's
    /// buttons addressable by their own ids.
    func onboardingPageIdentifier(_ id: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}
