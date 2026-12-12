import Foundation

/// How an age is written in words, a device setting of Settings › Appearance.
/// The one reader of its key: a screen that shows an age observes `key`
/// through `@AppStorage` and passes its `inForce` value on; anything drawn on
/// demand (the export, the doctor's PDF) reads `current`.
enum AgeFormat: String, CaseIterable, Identifiable, Sendable {
    /// Days, then weeks, then months.
    case automatic
    /// «3 months 12 days»; under a month, days only.
    case monthsDays
    /// «3.4 months»; under a month, as `automatic`.
    case monthsDecimal

    static let key = "ageFormat"

    static var current: AgeFormat {
        (UserDefaults.standard.string(forKey: key).flatMap(AgeFormat.init(rawValue:)) ?? .automatic).inForce
    }

    /// The setting is 1.6's: with its flag off Settings has no row for it.
    static var isOffered: Bool { ReleaseFlag.rhythm.isOn }

    /// The format an age is written in: with the 1.6 flag off the app is
    /// 1.5.0's, so a stored choice reads as `automatic` and stays stored.
    var inForce: AgeFormat { Self.isOffered ? self : .automatic }

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .automatic: return "settings.age_format.auto"
        case .monthsDays: return "settings.age_format.months_days"
        case .monthsDecimal: return "settings.age_format.months_decimal"
        }
    }

    /// The choice's second line before a baby exists: an age of 3 months and
    /// 12 days, which every format writes differently.
    var sample: String {
        let calendar = Calendar(identifier: .gregorian)
        let birth = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!
        let today = calendar.date(from: DateComponents(year: 2026, month: 4, day: 13, hour: 12))!
        return String(format: "settings.age_format.sample_fmt".l, Baby.describeAge(from: birth, to: today, format: self))
    }
}
