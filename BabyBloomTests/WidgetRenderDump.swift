import XCTest
import SwiftUI
@testable import BabyBloom

/// Not an assertion suite — a visual dump, the same idea as GrowthCardRenderDump.
/// Renders both widget sizes, across all five states the redesign defines, in
/// every shipped language and both themes, so the widget can be eyeballed
/// without adding it to a simulator home screen.
///
/// It also guards the things that actually broke: the widget used to render
/// hardcoded Russian, and its LocalizationManager could not see the app's
/// language at all — `testNonRussianLocalesRenderNoCyrillic` fails the English
/// and Spanish dumps if a Russian literal creeps back in. That guard reads
/// JSON keys only, so `testWidgetViewsFormatDatesInTheAppLanguage` covers the
/// half it structurally cannot see: output that would come from the ambient
/// locale rather than from the table. Since the minute-granularity change
/// every duration IS a table string, so today that test asserts an invariant
/// — widget output does not depend on the ambient locale — rather than a
/// live formatting path; a reintroduced unpinned `Text(_:style:)` is exactly
/// what would break it.
///
/// Run it, read `WIDGET_DIR` from the test log, open the files.
@MainActor
final class WidgetRenderDump: XCTestCase {

    /// Every state the redesign defines, so a truncation or an empty-looking
    /// card shows up as an image rather than as a bug report.
    ///
    /// Built per language, not once: the sleep duration is a formatted string
    /// in real life too, so a fixture that hardcoded one language's wording
    /// would put Russian in the English dump and look like the defect this
    /// file exists to catch.
    private static func states(now: Date) -> [(name: String, entry: BabyBloomEntry)] {
        let hourAgo = now.addingTimeInterval(-3600)
        let sleepStart = now.addingTimeInterval(-3780)
        let napLength = String(format: "duration.h_min".l, 1, 3)
        return [
            ("normal", BabyBloomEntry(date: now, babyName: "Vlad",
                                      lastFeedingTime: hourAgo, sleepStartTime: sleepStart,
                                      lastSleepDuration: napLength,
                                      todayFeedingCount: 6, isAsleep: false,
                                      nextFeedingTime: now.addingTimeInterval(4320))),
            ("due", BabyBloomEntry(date: now, babyName: "Vlad",
                                   lastFeedingTime: hourAgo, sleepStartTime: sleepStart,
                                   lastSleepDuration: napLength,
                                   todayFeedingCount: 6, isAsleep: false,
                                   nextFeedingTime: now.addingTimeInterval(-120))),
            ("asleep", BabyBloomEntry(date: now, babyName: "Vlad",
                                      lastFeedingTime: hourAgo, sleepStartTime: sleepStart,
                                      lastSleepDuration: napLength,
                                      todayFeedingCount: 6, isAsleep: true,
                                      nextFeedingTime: now.addingTimeInterval(4320))),
            ("empty", BabyBloomEntry(date: now, babyName: "Vlad",
                                     lastFeedingTime: nil, sleepStartTime: nil,
                                     lastSleepDuration: nil,
                                     todayFeedingCount: 0, isAsleep: false,
                                     nextFeedingTime: nil)),
            // A feed running for 12 min: the capsule shows the minutes, not the button.
            ("feeding", BabyBloomEntry(date: now, babyName: "Vlad",
                                       lastFeedingTime: now.addingTimeInterval(-720),
                                       sleepStartTime: sleepStart, lastSleepDuration: napLength,
                                       todayFeedingCount: 7, isAsleep: false,
                                       nextFeedingTime: now.addingTimeInterval(9_000),
                                       runningFeedStart: now.addingTimeInterval(-720),
                                       runningFeedTitle: .breastLeft)),
            ("bottle", BabyBloomEntry(date: now, babyName: "Vlad",
                                      lastFeedingTime: now.addingTimeInterval(-300),
                                      sleepStartTime: sleepStart, lastSleepDuration: napLength,
                                      todayFeedingCount: 7, isAsleep: false,
                                      nextFeedingTime: now.addingTimeInterval(9_500),
                                      runningFeedStart: now.addingTimeInterval(-300),
                                      runningFeedTitle: .bottle)),
            ("toddler", BabyBloomEntry(date: now, babyName: "Vlad",
                                       lastFeedingTime: hourAgo, sleepStartTime: sleepStart,
                                       lastSleepDuration: napLength,
                                       todayFeedingCount: 4, isAsleep: false,
                                       nextFeedingTime: nil)),
            // Nothing logged for five days: the time since reads whole days.
            ("stale", BabyBloomEntry(date: now, babyName: "Vlad",
                                     lastFeedingTime: now.addingTimeInterval(-5 * 86_400),
                                     sleepStartTime: sleepStart, lastSleepDuration: napLength,
                                     todayFeedingCount: 0, isAsleep: false,
                                     nextFeedingTime: now.addingTimeInterval(-5 * 86_400 + 10_800))),
            ("toddler-stale", BabyBloomEntry(date: now, babyName: "Vlad",
                                             lastFeedingTime: now.addingTimeInterval(-5 * 86_400),
                                             sleepStartTime: sleepStart, lastSleepDuration: napLength,
                                             todayFeedingCount: 0, isAsleep: false,
                                             nextFeedingTime: nil)),
        ]
    }

    private static let smallSize = CGSize(width: 158, height: 158)
    private static let mediumSize = CGSize(width: 338, height: 158)
    /// The smallest widgets iOS 17 still has, at the full 16 pt system margin:
    /// iPhone SE (2nd/3rd gen) and a 10.2" iPad. The medium's right column
    /// overflowed exactly there, where the 338 pt dump could not show it.
    private static let compactSizes: [(name: String, small: CGSize, medium: CGSize)] = [
        ("se", CGSize(width: 148, height: 148), CGSize(width: 321, height: 148)),
        ("ipad", CGSize(width: 141, height: 141), CGSize(width: 305, height: 141)),
    ]

    func testDumpWidgets() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("bb-widgets")
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let now = Date()
        for locale in ["en", "ru", "es"] {
            LocalizationManager.shared.setLanguage(locale)
            for (name, entry) in Self.states(now: now) {
                for dark in [false, true] {
                    let theme = dark ? "dark" : "light"
                    try dump("\(name)-small-\(locale)-\(theme)", BabyBloomSmallWidgetView(entry: entry),
                              size: Self.smallSize, dark: dark)
                    try dump("\(name)-medium-\(locale)-\(theme)", BabyBloomMediumWidgetView(entry: entry),
                              size: Self.mediumSize, dark: dark)
                }
                // Light only: the question at these sizes is fit, not colour.
                // The faint frame is the margin; content past it is overflow.
                for compact in Self.compactSizes {
                    try dump("\(name)-small-\(compact.name)-\(locale)",
                             framed(BabyBloomSmallWidgetView(entry: entry)),
                             size: compact.small, dark: false, inset: 16)
                    try dump("\(name)-medium-\(compact.name)-\(locale)",
                             framed(BabyBloomMediumWidgetView(entry: entry)),
                             size: compact.medium, dark: false, inset: 16)
                }
            }
        }

        print("WIDGET_DIR=\(dir.path)")
    }

    /// One sleep moment with the 1.6 release on: awake 1 h 25 min since the
    /// last sleep, or asleep 45 min; fed an hour ago unless `fed` is false.
    private static func sleepEntry(now: Date, asleep: Bool, firstSleep: Bool = false, fed: Bool = true,
                                   refusal: WidgetRefusal.Reason? = nil) -> BabyBloomEntry {
        let start = now.addingTimeInterval(asleep ? -45 * 60 : -148 * 60)
        return BabyBloomEntry(date: now, babyName: "Vlad",
                              lastFeedingTime: fed ? now.addingTimeInterval(-3600) : nil,
                              sleepStartTime: firstSleep ? nil : start,
                              lastSleepDuration: firstSleep || asleep ? nil : String(format: "duration.h_min".l, 1, 3),
                              todayFeedingCount: fed ? 6 : 0, isAsleep: asleep,
                              nextFeedingTime: fed ? now.addingTimeInterval(4320) : nil,
                              runningSleepID: asleep ? UUID() : nil,
                              runningSleepStart: asleep ? start : nil,
                              lastSleepEnd: firstSleep ? nil : now.addingTimeInterval(asleep ? -3 * 3600 : -85 * 60),
                              hasLoggedASleep: !firstSleep,
                              refusal: refusal,
                              refusalUntil: refusal.map { _ in now.addingTimeInterval(WidgetRefusal.shownFor) },
                              rhythmOn: true)
    }

    /// The sleep button's states, the 1.6 release forced on. Each refusal
    /// shows the capsule its tap leaves: a sleep already running or one that
    /// would overlap still runs (Woke Up), one ended elsewhere does not.
    func testDumpSleepWidgets() throws {
        forceRhythm(true)
        let folder = "bb-widgets-sleep"
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(folder)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { FitLanguage.restore() }

        let now = Date()
        let se = Self.compactSizes[0]
        for code in ["en", "ru", "fr", "de"] {
            FitLanguage.real(try XCTUnwrap(SupportedLanguage(rawValue: code))).apply()
            // Built after the language is set: the nap length is a formatted string.
            let small: [(String, BabyBloomEntry)] = [
                ("awake", Self.sleepEntry(now: now, asleep: false)),
                ("asleep", Self.sleepEntry(now: now, asleep: true)),
                ("first-sleep", Self.sleepEntry(now: now, asleep: false, firstSleep: true)),
                ("refusal-running", Self.sleepEntry(now: now, asleep: true, refusal: .running)),
                ("refusal-overlap", Self.sleepEntry(now: now, asleep: true, refusal: .overlap)),
                ("refusal-ended", Self.sleepEntry(now: now, asleep: false, refusal: .ended)),
            ]
            let medium: [(String, BabyBloomEntry)] = [
                ("awake", Self.sleepEntry(now: now, asleep: false)),
                ("asleep", Self.sleepEntry(now: now, asleep: true)),
                ("no-feeding", Self.sleepEntry(now: now, asleep: false, fed: false)),
                ("refusal", Self.sleepEntry(now: now, asleep: true, refusal: .overlap)),
            ]
            for dark in [false, true] {
                let theme = dark ? "dark" : "light"
                for (name, entry) in small {
                    try dump("sleep-small-\(name)-\(code)-\(theme)", BabyBloomSleepWidgetView(entry: entry),
                             size: Self.smallSize, dark: dark, folder: folder)
                }
                for (name, entry) in medium {
                    try dump("sleep-medium-\(name)-\(code)-\(theme)", BabyBloomMediumWidgetView(entry: entry),
                             size: Self.mediumSize, dark: dark, folder: folder)
                }
            }
            // The 375 pt phone the look measures on, at the full margin.
            for (name, entry) in small {
                try dump("sleep-small-\(name)-se-\(code)", framed(BabyBloomSleepWidgetView(entry: entry)),
                         size: se.small, dark: false, inset: 16, folder: folder)
            }
            for (name, entry) in medium {
                try dump("sleep-medium-\(name)-se-\(code)", framed(BabyBloomMediumWidgetView(entry: entry)),
                         size: se.medium, dark: false, inset: 16, folder: folder)
            }
        }

        // Both capsule words in every language, at the look's 116 pt small
        // and 138.5 pt medium half: the steps of ViewThatFits, side by side.
        for language in SupportedLanguage.available {
            FitLanguage.real(language).apply()
            for asleep in [false, true] {
                let entry = Self.sleepEntry(now: now, asleep: asleep)
                let state = asleep ? "asleep" : "awake"
                try dump("capsule-small-\(state)-\(language.rawValue)", framed(BabyBloomSleepWidgetView(entry: entry)),
                         size: se.small, dark: false, inset: 16, folder: folder)
                try dump("capsule-medium-\(state)-\(language.rawValue)", framed(BabyBloomMediumWidgetView(entry: entry)),
                         size: se.medium, dark: false, inset: 16, folder: folder)
            }
        }

        print("WIDGET_SLEEP_DIR=\(dir.path)")
    }

    private func framed<V: View>(_ view: V) -> some View {
        view.overlay(Rectangle().stroke(.white.opacity(0.25), lineWidth: 0.5))
    }

    /// The regression this task fixes: every widget-rendered key must resolve
    /// in every language. A missing key falls back to the key itself, so a
    /// dotted "widget.last_feed" in the output means a broken translation.
    /// The list is the keys the widget's code reads, and nothing else.
    func testEveryWidgetKeyResolvesInEveryLanguage() {
        let keys = [
            "brand.name", "baby.default_name", "tab.feeding", "tab.sleep",
            "duration.min_only", "duration.h_min", "duration.h_only",
            // Whole days since the last feed, from 48 hours: the two forms
            // every shipped language holds.
            "duration.days.one", "duration.days.other",
            "status.feeding_going",
            "widget.description_small", "widget.name_medium",
            "widget.description_medium",
            // The countdown redesign's keys — the widget's whole reason for
            // being now lives in these, so this guard is pointless without them.
            "widget.feeding_in", "widget.time_to_feed", "widget.last_feed",
            "widget.overdue_by",
            "widget.log_first_feeding", "widget.sleeping",
            // The start-feeding capsule's label and its VoiceOver label.
            "button.start_feeding",
            // The sleep button, its widget and its refusal lines.
            "sleeplog.fell_asleep", "button.woke_up", "widget.awake_for", "widget.log_first_sleep",
            "widget.refusal.running", "widget.refusal.overlap", "widget.refusal.ended",
            "widget.name_sleep", "widget.description_sleep", "widget.description_medium_sleep",
        ]
        for locale in ["en", "ru", "es"] {
            LocalizationManager.shared.setLanguage(locale)
            for key in keys {
                XCTAssertNotEqual(key.l, key, "\(key) has no \(locale) translation")
            }
        }
    }

    /// English and Spanish must contain no Cyrillic — the exact defect that
    /// shipped before: a Russian widget for the store's default audience.
    func testNonRussianLocalesRenderNoCyrillic() {
        let cyrillic = CharacterSet(charactersIn: "\u{0410}"..."\u{044F}")
        for locale in ["en", "es"] {
            LocalizationManager.shared.setLanguage(locale)
            for key in ["widget.today_count", "widget.feedings_count",
                        "widget.description_small", "widget.name_medium",
                        "widget.description_medium", "status.sleeping_now",
                        "baby.default_name",
                        "widget.feeding_in", "widget.time_to_feed", "widget.last_feed",
                        "widget.overdue_by",
                        "widget.log_first_feeding", "widget.sleeping", "widget.today_short"] {
                XCTAssertNil(key.l.rangeOfCharacter(from: cyrillic),
                             "\(key) is still Russian in \(locale): \(key.l)")
            }
        }
    }

    /// History first: `Text(_:style:)` is formatted by SwiftUI from `\.locale`,
    /// which nothing in a widget process sets, and a Russian widget once read
    /// "Кормление через" over an English "1 hr, 11 min". The minute-granularity
    /// change then removed live text entirely — every duration is now a static
    /// JSON-table string — so what this test asserts today is the resulting
    /// INVARIANT: widget output must not depend on the ambient locale.
    ///
    /// The check: render each view under two DIFFERENT ambient locales; the
    /// renders must be byte-identical. Table strings are identical trivially;
    /// a reintroduced `Text(_:style:)` without the defensive `formattingLocale`
    /// pin diverges and fails here. The control render — a date-styled `Text`
    /// with no pin — proves the renderer honours the ambient locale at all, so
    /// an identical pair means "independent", not "ImageRenderer ignores
    /// locale".
    ///
    /// It does NOT check that the pinned locale is applied to a widget by
    /// WidgetKit, nor that the Russian wording is idiomatic; and it reads the
    /// pinned VALUE at the seam (`WidgetCopy.formattingLocale`) rather than
    /// out of the rendered glyphs.
    func testWidgetViewsFormatDatesInTheAppLanguage() throws {
        let russian = Locale(identifier: "ru_RU")
        let spanish = Locale(identifier: "es_419")
        let now = Date()
        // 30 s off a whole minute: `.relative` re-reads `Date()` on every
        // render, and a pair straddling a tick would differ for a reason that
        // has nothing to do with locale.
        let due = now.addingTimeInterval(72 * 60 + 30)
        let entry = BabyBloomEntry(date: now, babyName: "Vlad",
                                   lastFeedingTime: now.addingTimeInterval(-3600),
                                   sleepStartTime: nil, lastSleepDuration: nil,
                                   todayFeedingCount: 6, isAsleep: false,
                                   nextFeedingTime: due)

        let control = CGSize(width: 200, height: 40)
        XCTAssertNotEqual(try render(Text(due, style: .relative), size: control, ambient: russian),
                          try render(Text(due, style: .relative), size: control, ambient: spanish),
                          "the renderer ignores the ambient locale — this test proves nothing")

        for (language, identifier) in [("en", "en_US"), ("ru", "ru_RU"), ("es", "es_419")] {
            LocalizationManager.shared.setLanguage(language)
            // The language's region with the device's hour cycle on top.
            let pinned = WidgetCopy.formattingLocale
            XCTAssertEqual(Locale.Components(locale: pinned).languageComponents.languageCode?.identifier,
                           String(identifier.prefix(2)), "\(language) formats system output through the wrong locale")
            XCTAssertEqual(pinned.region?.identifier, String(identifier.dropFirst(3)), "\(language)")
            XCTAssertEqual(pinned.hourCycle, Locale.current.hourCycle, "\(language): not the device's clock")

            let views: [(String, AnyView, CGSize)] = [
                ("small", AnyView(BabyBloomSmallWidgetView(entry: entry)), Self.smallSize),
                ("medium", AnyView(BabyBloomMediumWidgetView(entry: entry)), Self.mediumSize),
            ]
            for (name, view, size) in views {
                XCTAssertEqual(try render(view, size: size, ambient: russian),
                               try render(view, size: size, ambient: spanish),
                               "\(name) in \(language) formats dates from the ambient locale, "
                               + "not the app's — the countdown will render in the wrong language")
            }
        }
    }

    /// `WidgetBackground` stands in for the widget's `.containerBackground`,
    /// which is only available inside a real widget container — a view
    /// rendered in-process by `ImageRenderer` gets neither that background
    /// nor the system's own corner mask and margins. Without this wrapper the
    /// dump would just be white text on nothing. The 11 pt inset stands in for
    /// the container's content margins, which the system applies and this
    /// process does not; it is an approximation of a system metric, so treat
    /// truncation seen at exactly the edge as a hint, not a verdict. The
    /// compact sizes use the full 16 pt, the worst case for fit.
    ///
    /// This is a stand-in, not the real thing: it proves the CONTENT lays out
    /// and translates correctly, nothing more. It cannot catch a
    /// container-level defect — a lost corner radius, a margin regression, the
    /// gradient not reaching the container's edge. That is exactly how the
    /// bug this branch fixes shipped once already: the in-process dump looked
    /// correct while the real widget, framed by the system container, did
    /// not. A green run here is not evidence the widget looks right on a home
    /// screen — only Step 4's simulator screenshot is.
    private func dump<V: View>(_ name: String, _ view: V, size: CGSize, dark: Bool,
                               inset: CGFloat = 11, folder: String = "bb-widgets") throws {
        let framed = ZStack {
            WidgetBackground()
            view.padding(inset)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, dark ? .dark : .light)

        let renderer = ImageRenderer(content: framed)
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else {
            return XCTFail("could not render \(name)")
        }
        try data.write(to: URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(folder)
            .appendingPathComponent("\(name).png"))
    }

    /// Same framing as `dump`, with an ambient locale forced from OUTSIDE the
    /// view — which is what makes a missing in-view locale pin observable.
    private func render<V: View>(_ view: V, size: CGSize, ambient: Locale) throws -> Data {
        let framed = ZStack {
            WidgetBackground()
            view.padding(11)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.locale, ambient)

        let renderer = ImageRenderer(content: framed)
        renderer.scale = 2
        guard let data = renderer.uiImage?.pngData() else {
            throw XCTSkip("ImageRenderer produced no image")
        }
        return data
    }
}
