import Foundation
import SwiftData

// MARK: - Baby Profile
@Model
final class Baby {
    var id: UUID = UUID()
    var name: String = ""
    var birthDate: Date = Date()
    var gender: Gender = Gender.female
    /// For the words that agree with the baby (ru «уснула», `L.gendered`).
    var isGirl: Bool { gender == .female }
    var feedingType: FeedingType = FeedingType.breast
    var photoData: Data?
    var createdAt: Date = Date()

    /// Weight at birth. The anchor for everything the first two weeks are about:
    /// a newborn physiologically loses 5–10% of it and should be back to it by
    /// day 10–14. `nil` is a permanently valid state — a parent may simply not
    /// know it, and no feature may hard-require it.
    var birthWeightKg: Double?

    /// Completed weeks of gestation at birth. `nil` means "not stated" and is
    /// treated as term. Only used to derive `correctedAgeDays`.
    var gestationalWeeks: Int?

    // The sleep schedule. Each `nil` reads the age's default through
    // `sleepSchedule`, so a profile saved before these fields existed gets a
    // schedule with no step by the parent; no unique constraint, the store is
    // meant to sync.
    /// Wake time, minutes from local midnight.
    var sleepWakeMinutes: Int?
    /// Bedtime, minutes from local midnight.
    var sleepBedtimeMinutes: Int?
    /// The nap count the parent chose; `nil` is "Auto".
    var sleepNapCountManual: Int?
    /// The plan's hints switch; `nil` is on.
    var sleepHintsOn: Bool?
    /// The nap times the parent fixed: two per nap of the parent's count,
    /// start then end, minutes from local midnight; -1 is a time the plan
    /// fills. `nil` is none fixed. Read through `sleepSchedule`.
    var sleepFixedNapTimes: [Int]?

    // Relationships
    @Relationship(deleteRule: .cascade, inverse: \FeedingEntry.baby) var feedingEntries: [FeedingEntry]? = []
    @Relationship(deleteRule: .cascade, inverse: \SleepEntry.baby) var sleepEntries: [SleepEntry]? = []
    @Relationship(deleteRule: .cascade, inverse: \DiaperEntry.baby) var diaperEntries: [DiaperEntry]? = []
    @Relationship(deleteRule: .cascade, inverse: \GrowthEntry.baby) var growthEntries: [GrowthEntry]? = []
    @Relationship(deleteRule: .cascade, inverse: \CustomEvent.baby) var customEvents: [CustomEvent]? = []
    @Relationship(deleteRule: .cascade, inverse: \DoctorVisit.baby) var doctorVisits: [DoctorVisit]? = []
    @Relationship(deleteRule: .cascade, inverse: \DoctorQuestion.baby) var doctorQuestions: [DoctorQuestion]? = []
    @Relationship(deleteRule: .cascade, inverse: \Medicine.baby) var medicines: [Medicine]? = []

    init(name: String, birthDate: Date, gender: Gender, feedingType: FeedingType) {
        self.id = UUID()
        self.name = name
        self.birthDate = birthDate
        self.gender = gender
        self.feedingType = feedingType
        self.createdAt = Date()
    }

    // MARK: Computed
    var ageInDays: Int { Self.days(from: birthDate) }

    var ageInWeeks: Int { ageInDays / 7 }

    var ageInMonths: Int { Self.months(from: birthDate) }

    var ageDescription: String { Self.describeAge(from: birthDate) }

    func ageDescription(_ format: AgeFormat) -> String { Self.describeAge(from: birthDate, format: format) }

    // MARK: Corrected age (prematurity)

    /// Born before 37 completed weeks — the threshold at which growth references
    /// expect a corrected age.
    var isPreterm: Bool { Self.isPreterm(gestationalWeeks: gestationalWeeks) }

    /// The date this baby would have been born on had the pregnancy reached term.
    ///
    /// Correcting the age *is* shifting this reference date forward, and deriving
    /// everything from it keeps days, weeks and months on one calendar code path
    /// instead of three hand-rolled ones that can disagree.
    ///
    /// Correction stops once the baby is two years old, the usual clinical
    /// convention, so beyond that this is just `birthDate`.
    var correctedBirthDate: Date {
        Self.correctedBirthDate(birthDate: birthDate, gestationalWeeks: gestationalWeeks)
    }

    /// Age corrected for prematurity, in days, never negative.
    ///
    /// A baby born at 32 weeks is, on its 100th day of life, developmentally
    /// closer to a 44-day-old term baby; measuring its weight against a 100-day
    /// reference would invent a problem that is not there. In the first weeks a
    /// very preterm baby corrects to 0 — that is correct, not a bug.
    ///
    /// This is the age every growth reference in `Core/Growth` expects. The one
    /// deliberate exception is newborn weight loss, which is measured from the
    /// actual birth: the physiological drop follows delivery, not term.
    var correctedAgeDays: Int { max(0, Self.days(from: correctedBirthDate)) }

    /// Corrected age in whole months, for copy that talks in months.
    var correctedAgeMonths: Int { max(0, Self.months(from: correctedBirthDate)) }

    /// Corrected age for display, or `nil` for a baby born at term — the UI
    /// should only ever show a second age when it genuinely differs from the first.
    var correctedAgeDescription: String? { correctedAgeDescription(.current) }

    func correctedAgeDescription(_ format: AgeFormat) -> String? {
        guard isPreterm else { return nil }
        return Self.describeAge(from: correctedBirthDate, format: format)
    }

    // MARK: Age helpers

    private static let termWeeks = 40
    private static let pretermThresholdWeeks = 37
    private static let minGestationalWeeks = 22
    /// Two years, after which prematurity is no longer corrected for.
    private static let correctionCutoffDays = 730

    /// Ages are counted in Gregorian days and months, whatever the phone's
    /// calendar: on a Hebrew or Islamic calendar `Calendar.current` counts
    /// lunar months, and «2 months» would mean something else than a
    /// paediatrician's chart.
    private static var ageCalendar: Calendar { Calendar(identifier: .gregorian) }

    /// `isPreterm` and `correctedBirthDate` as pure functions of the two fields
    /// they read.
    ///
    /// Static as well as stored because onboarding has to score the birth
    /// weight against the WHO tables BEFORE any `Baby` exists — and it must do
    /// it by this rule, not by a second copy of the 40-week arithmetic sitting
    /// in a view, free to drift from this one. The instance members above are
    /// now the only callers that read the stored fields.
    static func isPreterm(gestationalWeeks: Int?) -> Bool {
        (gestationalWeeks ?? termWeeks) < pretermThresholdWeeks
    }

    /// - Parameter now: the moment the two-year correction cutoff is measured
    ///   against. Defaulted so the instance property reads today, and injectable
    ///   so the rule is testable without waiting two years.
    static func correctedBirthDate(birthDate: Date,
                                   gestationalWeeks: Int?,
                                   now: Date = AppClock.now) -> Date {
        let ageInDays = days(from: birthDate, to: now)
        guard isPreterm(gestationalWeeks: gestationalWeeks),
              let weeks = gestationalWeeks,
              ageInDays <= correctionCutoffDays else {
            return birthDate
        }
        // Guard against nonsense stored ages producing an absurd correction.
        let clamped = min(max(weeks, minGestationalWeeks), termWeeks)
        let offsetDays = (termWeeks - clamped) * 7
        return ageCalendar.date(byAdding: .day, value: offsetDays, to: birthDate) ?? birthDate
    }

    /// Whole days and months between the two calendar days: the age steps at
    /// midnight, not at the hour of birth. A baby born at 20:00 turned six
    /// months at 20:00, and the plan, its reminders and the bedtime made that
    /// morning stood on the five-month row until then.
    private static func days(from date: Date, to end: Date = AppClock.now) -> Int {
        ageCalendar.dateComponents([.day], from: ageCalendar.startOfDay(for: date),
                                   to: ageCalendar.startOfDay(for: end)).day ?? 0
    }

    static func months(from date: Date, to end: Date = AppClock.now) -> Int {
        ageCalendar.dateComponents([.month], from: ageCalendar.startOfDay(for: date),
                                   to: ageCalendar.startOfDay(for: end)).month ?? 0
    }

    /// The days since the `months`-th monthly birthday, and the length of the
    /// month that birthday starts.
    private static func daysPast(_ months: Int, from date: Date, to end: Date) -> (rest: Int, monthLength: Int) {
        let birth = ageCalendar.startOfDay(for: date)
        guard let birthday = ageCalendar.date(byAdding: .month, value: months, to: birth),
              let next = ageCalendar.date(byAdding: .month, value: months + 1, to: birth) else { return (0, 30) }
        return (max(0, days(from: birthday, to: end)), days(from: birthday, to: next))
    }

    /// The number and its word are joined by a no-break space, so a wrapped
    /// line never starts with «месяца» alone (DECISIONS 2026-11-06); the glue
    /// is inside the `age.*` templates, so every caller gets it from here.
    /// - Parameter end: the moment the age is read at — today by default; the
    ///   weight chart passes a weighing's date to say how old the baby was then.
    /// - Parameter format: the parent's age format; a screen that shows the
    ///   age passes the value it observes, so a change redraws it.
    static func describeAge(from date: Date, to end: Date = AppClock.now,
                            format: AgeFormat = .current) -> String {
        let days = max(0, self.days(from: date, to: end))
        let months = max(0, self.months(from: date, to: end))
        // The two counted formats start the months at the first monthly
        // birthday, so a February baby reads «1 month» on day 28, not «28 days».
        // Automatic keeps its own day-30 rule below.
        let underAMonth = months == 0
        switch format {
        case .automatic:
            break
        case .monthsDays:
            if underAMonth { return PluralFamily.ageDays.text(days) }
            let rest = daysPast(months, from: date, to: end).rest
            guard rest > 0 else { return PluralFamily.ageMonths.text(months) }
            return String(format: "age.months_days_fmt".l, PluralFamily.ageMonths.text(months),
                          PluralFamily.ageDays.text(rest))
        case .monthsDecimal:
            if underAMonth { break }
            let past = daysPast(months, from: date, to: end)
            // Whole tenths, rounded down as an age is: a day before the next
            // month is not yet «4.0». Counted in integers, since 3 + 0.3 is
            // 3.2999… in binary.
            let tenths = months * 10 + past.rest * 10 / max(1, past.monthLength)
            return PluralFamily.ageMonthsDecimal.text(Double(tenths) / 10)
        }
        if days < 7 {
            return PluralFamily.ageDays.text(days)
        } else if days < 30 || months == 0 {
            // Day 30 of a 31-day month is not yet a calendar month: without the
            // second condition it read "0 months".
            let weeks = days / 7
            return PluralFamily.ageWeeks.text(weeks)
        } else {
            return PluralFamily.ageMonths.text(months)
        }
    }

    enum Gender: String, Codable, CaseIterable {
        case male = "male"
        case female = "female"

        /// Localization key — use `.l` in views
        var displayName: String {
            switch self {
            case .male: return "baby.gender.male"
            case .female: return "baby.gender.female"
            }
        }

        var icon: String {
            switch self {
            case .male: return "person.fill"
            case .female: return "person.fill"
            }
        }
    }

    enum FeedingType: String, Codable, CaseIterable {
        case breast = "breast"
        case formula = "formula"
        case mixed = "mixed"

        /// Localization key — use `.l` in views
        var displayName: String {
            switch self {
            case .breast: return "baby.feeding.breast"
            case .formula: return "baby.feeding.formula"
            case .mixed: return "baby.feeding.mixed"
            }
        }

        var icon: String {
            switch self {
            case .breast: return "heart.fill"
            case .formula: return "drop.fill"
            case .mixed: return "heart.circle.fill"
            }
        }
    }
}
