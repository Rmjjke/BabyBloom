import Foundation

/// The "did you know" pool for onboarding page 7.
///
/// Selection is pure and seeded so it is testable and so repeat onboardings
/// vary; the FACT is chosen from what we already know by page 7 — the baby's
/// age and feeding type — which is what makes the screen read as written for
/// this child rather than for everyone.
enum OnboardingFacts {

    struct Fact: Equatable {
        /// Localization key of the body; `%@` is the baby's name where present.
        let key: String
        /// The number the view animates counting up.
        let number: Int
        /// Age gate in months, inclusive lower / exclusive upper.
        let ageRange: Range<Int>
        /// nil = any feeding type.
        let feeding: Baby.FeedingType?
        /// Localization key naming the authority behind the fact.
        let sourceKey: String
        /// Where the fact comes from. Every fact must carry one — App Review
        /// (guideline 1.4.1) requires health information to cite its source,
        /// and a fact we cannot source does not belong in the pool.
        let source: URL

        /// The words under the figure saying what it counts. Nil where the
        /// figure is one end of a range («8–12», «3–4 hours»): a lone end
        /// misleads, so that fact shows no figure. A plan variant shares its
        /// fact's caption.
        var captionKey: String? { Self.captionKeys[key] }

        private static let captionKeys: [String: String] = [
            "onboarding.fact.newborn1":      "onboarding.fact.newborn1_caption",
            "onboarding.plan.fact_newborn2": "onboarding.fact.newborn2_caption",
            "onboarding.fact.infant1":       "onboarding.fact.infant1_caption",
            "onboarding.fact.older1":        "onboarding.fact.older1_caption",
            "onboarding.fact.older2":        "onboarding.fact.older2_caption",
        ]
    }

    private static let aapFeedingAmounts = URL(string: "https://www.healthychildren.org/English/ages-stages/baby/feeding-nutrition/Pages/how-often-and-how-much-should-your-baby-eat.aspx")!
    private static let nhsSleep = URL(string: "https://www.nhs.uk/baby/caring-for-a-newborn/helping-your-baby-to-sleep/")!

    /// Order is stable on purpose: the seed indexes into the eligible subset,
    /// so a new fact appended at the end never reshuffles existing picks.
    /// The `onboarding.plan.` keys came with the day plan: their second
    /// sentence says what the log keeps; the first and its number stayed.
    static let pool: [Fact] = [
        Fact(key: "onboarding.fact.newborn1", number: 12, ageRange: 0..<2,   feeding: nil,
             sourceKey: "source.aap_feeding_amount", source: aapFeedingAmounts),
        Fact(key: "onboarding.plan.fact_newborn2", number: 18, ageRange: 0..<2,   feeding: nil,
             sourceKey: "source.nhs_sleep", source: nhsSleep),
        Fact(key: "onboarding.fact.infant1",  number: 6,  ageRange: 2..<5,   feeding: nil,
             sourceKey: "source.nhs_sleep", source: nhsSleep),
        Fact(key: "onboarding.plan.fact_infant2", number: 8,  ageRange: 2..<5,   feeding: nil,
             sourceKey: "source.aap_feeding_amount", source: aapFeedingAmounts),
        Fact(key: "onboarding.fact.older1",   number: 6,  ageRange: 5..<36,  feeding: nil,
             sourceKey: "source.who_complementary",
             source: URL(string: "https://www.who.int/health-topics/complementary-feeding")!),
        // The weight-for-age page, not the standards index: the fact's claim
        // («от рождения до 5 лет») is that page's own chart titles, so the
        // citation states what the fact states — review found the previous
        // doubling claim was not on the cited page, and a citation that does
        // not support its sentence is worse for App Review than none.
        // Open-ended: the growth charts are the one fact that still holds for
        // a child of three or more, who would otherwise get the newborn fallback.
        Fact(key: "onboarding.fact.older2",   number: 5,  ageRange: 5..<Int.max, feeding: nil,
             sourceKey: "source.who_standards",
             source: URL(string: "https://www.who.int/tools/child-growth-standards/standards/weight-for-age")!),
        Fact(key: "onboarding.fact.breast1",  number: 3,  ageRange: 0..<12,  feeding: .breast,
             sourceKey: "source.aap_breastfeeding",
             source: URL(string: "https://www.healthychildren.org/English/ages-stages/baby/breastfeeding/Pages/How-Often-to-Breastfeed.aspx")!),
        Fact(key: "onboarding.plan.fact_formula1", number: 4,  ageRange: 0..<12,  feeding: .formula,
             sourceKey: "source.aap_formula",
             source: URL(string: "https://www.healthychildren.org/English/ages-stages/baby/formula-feeding/Pages/amount-and-schedule-of-formula-feedings.aspx")!),
    ]

    /// Age-eligible facts for this baby; feeding-typed facts require a match
    /// (mixed feeding matches both, since both rhythms apply to that parent).
    static func eligible(ageMonths: Int, feedingType: Baby.FeedingType) -> [Fact] {
        pool.filter { fact in
            guard fact.ageRange.contains(max(0, ageMonths)) else { return false }
            guard let needed = fact.feeding else { return true }
            return feedingType == needed || feedingType == .mixed
        }
    }

    /// The fact for this launch. Deterministic under a seed; the caller passes
    /// something launch-varying (we use seconds-of-day) for variety.
    static func pick(ageMonths: Int, feedingType: Baby.FeedingType, seed: Int) -> Fact {
        let candidates = eligible(ageMonths: ageMonths, feedingType: feedingType)
        // The 0..<2 bracket always has entries; a defensive fallback keeps a
        // future pool edit from ever leaving the page blank.
        guard !candidates.isEmpty else { return pool[0] }
        return candidates[abs(seed) % candidates.count]
    }

    /// Body text with the name substituted.
    static func body(for fact: Fact, name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return fill(fact.key.l, name: trimmed.isEmpty ? "baby.default_name".l : trimmed)
    }

    /// Only a text that takes a string argument (`%@`, `%1$@`) goes through
    /// `String(format:)`: in one without it, a translation's "80% s" would
    /// read as a specifier with no matching argument and crash.
    static func fill(_ text: String, name: String) -> String {
        FormatSplit.arguments(in: text).contains { $0.conversion == "@" } ? String(format: text, name) : text
    }
}
