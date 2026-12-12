import WidgetKit
import SwiftUI

// MARK: - Widget Timeline Entry
struct BabyBloomEntry: TimelineEntry {
    let date: Date
    let babyName: String
    let lastFeedingTime: Date?
    /// Start of the most recent sleep. Carried as a DATE so a running sleep
    /// can tick alongside the hero instead of freezing at fetch time.
    let sleepStartTime: Date?
    /// Only honest once the sleep has ended and its length has stopped
    /// moving; a running sleep is rendered from `sleepStartTime` instead.
    let lastSleepDuration: String?
    let todayFeedingCount: Int
    let isAsleep: Bool
    /// When the next feed is due. `nil` for two different reasons, and the
    /// views render a different thing for each: nothing logged yet (the
    /// invitation), and 12+ months, where the app deliberately does not
    /// predict (elapsed time instead).
    let nextFeedingTime: Date?
    /// Start of a feeding timer that is running now (any kind). It turns the
    /// start button into a link with the elapsed minutes.
    var runningFeedStart: Date? = nil
    /// Its Live Activity title, for the same glyph there and here (a bottle
    /// shows a drop, a breastfeed a heart).
    var runningFeedTitle: TimerTitle? = nil
    /// False until onboarding has created a Baby. The capsule then only opens
    /// the app: a feed started before onboarding would be found hours later
    /// as a timer nobody started.
    var hasBaby = true
    /// The moment `-BBNow` pinned, when it did. The timeline's dates stay
    /// real (an entry dated in the past or future is never shown); the views
    /// read `now`, which stands on the pin like the app does.
    var pinnedNow: Date? = nil
    /// The pin runs in real time (`-BBNowTick`): each later entry stands on
    /// the pin moved on by its own distance from the first.
    var pinTicks = false
    /// The newest running sleep: the id "Woke Up" stops, and its start for
    /// the small Sleep widget. Not `sleepStartTime`: after one of the 1.4.0
    /// pair of running sleeps is stopped, the newest record is finished while
    /// an older one still runs.
    var runningSleepID: UUID? = nil
    var runningSleepStart: Date? = nil
    /// The newest finished sleep's end, for "Awake for".
    var lastSleepEnd: Date? = nil
    var hasLoggedASleep = false
    /// The last sleep tap's refusal, while it is shown. The timeline clears
    /// both from its first entry at or after `refusalUntil`.
    var refusal: WidgetRefusal.Reason? = nil
    var refusalUntil: Date? = nil
    /// The 1.6 release, as the extension reads its App Group mirror. Off, the
    /// medium and a placed Sleep widget draw exactly as 1.5.0 did.
    var rhythmOn = false
    /// The baby's, from the App Group store, for the sleep words that agree
    /// with it (ru «Уснула»); nil before onboarding.
    var girl: Bool? = nil

    /// The moment every duration and "today" is counted from.
    var now: Date { pinnedNow ?? date }

    var hasLoggedAFeeding: Bool { lastFeedingTime != nil }

    /// The same snapshot at a different minute — how the provider turns one
    /// fetch into a per-minute timeline without re-reading the store.
    /// Adding a field to this struct? It must be copied here too, or every
    /// entry after the first silently freezes it at the fetch-time value.
    func at(_ date: Date) -> BabyBloomEntry {
        BabyBloomEntry(date: date,
                       babyName: babyName,
                       lastFeedingTime: lastFeedingTime,
                       sleepStartTime: sleepStartTime,
                       lastSleepDuration: lastSleepDuration,
                       todayFeedingCount: todayFeedingCount,
                       isAsleep: isAsleep,
                       nextFeedingTime: nextFeedingTime,
                       runningFeedStart: runningFeedStart,
                       runningFeedTitle: runningFeedTitle,
                       hasBaby: hasBaby,
                       pinnedNow: pinTicks ? pinnedNow?.addingTimeInterval(date.timeIntervalSince(self.date)) : pinnedNow,
                       pinTicks: pinTicks,
                       runningSleepID: runningSleepID,
                       runningSleepStart: runningSleepStart,
                       lastSleepEnd: lastSleepEnd,
                       hasLoggedASleep: hasLoggedASleep,
                       refusal: refusal,
                       refusalUntil: refusalUntil,
                       rhythmOn: rhythmOn,
                       girl: girl)
    }

    /// One fetch spread over the refresh window: one entry per minute, plus
    /// one exactly at the due moment. Every duration the views show is a
    /// static string computed from the entry's date (minutes by decision,
    /// never seconds), so the entries ARE the clock — WidgetKit swaps them in
    /// on schedule and nothing is ever staler than a minute. Live
    /// `Text(_:style:)` was the previous mechanism and could not drop its
    /// seconds component.
    func timeline() -> (entries: [BabyBloomEntry], refresh: Date) {
        let refresh = date.addingTimeInterval(15 * 60)
        var dates = stride(from: TimeInterval(0), to: 15 * 60, by: 60)
            .map { date.addingTimeInterval($0) }
        // Real dates on purpose: WidgetKit swaps entries on the device clock.
        // Under a pinned `-BBNow` a due moment rarely falls in this window,
        // and the views read the due state from the entry's pinned `now`.
        if let due = nextFeedingTime, due > date, due < refresh {
            dates.append(due)
        }
        // The refusal leaves at its own second, not up to a minute late.
        // Its time is on the app's clock, so it is placed by its distance
        // from `now`.
        if let until = refusalUntil {
            let leaves = date.addingTimeInterval(until.timeIntervalSince(now))
            if leaves > date, leaves < refresh { dates.append(leaves) }
        }
        // Set first: a due moment on the minute grid would otherwise produce
        // two entries with an equal date, and equal-date behaviour is
        // WidgetKit's to define, not ours to lean on.
        let entries = Array(Set(dates)).sorted().map { moment -> BabyBloomEntry in
            var entry = at(moment)
            // The refusal's moment is the app's clock, so it is compared
            // with `now`, which stands on a pin as the app's does.
            if let until = entry.refusalUntil, entry.now >= until {
                entry.refusal = nil
                entry.refusalUntil = nil
            }
            return entry
        }
        return (entries, refresh)
    }
}

/// The brand gradient, as the widget's CONTAINER background rather than a
/// background on the content.
///
/// It used to be `.background(...)` on the inner stack while the container
/// kept `.fill.tertiary`. The content sits inside the system's margins, so the
/// gradient rendered as a square-cornered rectangle with the container's own
/// near-black fill showing around it as a frame — the whole reason this
/// redesign started. Nothing in-process catches that: a view rendered outside
/// a widget container has neither margins nor a container background.
struct WidgetBackground: View {
    var body: some View {
        LinearGradient(colors: [Color("BBGradientStart"), Color("BBGradientEnd")],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Wording shared by both sizes, so the two cannot describe the same state
/// differently.
enum WidgetCopy {
    /// The locale any future `Text(_:style:)` in the widget would format
    /// through — the one `appLanguageEnvironment` pins on both views (the
    /// language's `environmentLocale`), named here for the render-dump guard
    /// test. The widget renders no live text today, but a Russian widget once
    /// read "1 hr, 11 min" because nothing set the locale, and the pin stops a
    /// reintroduced `Text(style:)` from regressing silently. A future clock
    /// time keeps the device's 12/24-hour cycle like the app's own.
    static var formattingLocale: Locale { LocalizationManager.shared.language.environmentLocale }

    /// A duration as the widget speaks it: whole minutes through the app's
    /// JSON strings, never seconds: "2 мин 0 с"
    /// implies a precision no glanceable widget should claim. `Text(_:style:)`
    /// cannot do this (its units are not configurable), which is why the
    /// timeline carries one entry per minute instead and every duration is
    /// computed statically from the ENTRY's date.
    ///
    /// Countdowns round UP so the widget never promises "0 мин" while time
    /// remains; elapsed values round down, as clocks do.
    static func minutesText(_ interval: TimeInterval, countdown: Bool = false) -> String {
        DurationText.minutes(countdown ? Int(ceil(interval / 60)) : Int(interval / 60))
    }

    /// Time since something happened (the last feed, the moment a feed was
    /// due): from 48 hours whole days, rounded down, as Home writes them
    /// («5 дней»), where «131 ч 5 мин» left the reader to divide. A duration
    /// that is not time since an event, such as a running or ended timer or
    /// a sleep's length, stays in `minutesText`.
    static func elapsedText(_ interval: TimeInterval) -> String {
        let hours = Int(max(0, interval) / 3600)
        guard hours >= 48 else { return minutesText(interval) }
        let days = hours / 24
        return PluralFamily.durationDays.text(days)
    }

    /// `nil` in the due state on purpose: the hero there is already a whole
    /// sentence ("Time to feed"), and a "Feeding in" label above it read as a
    /// broken one.
    static func headline(for entry: BabyBloomEntry) -> String? {
        guard let next = entry.nextFeedingTime else { return "widget.last_feed".l }
        return next > entry.now ? "widget.feeding_in".l : nil
    }

    /// True once the due moment has passed. The timeline places an entry
    /// exactly at that moment, so this flips without polling.
    static func isDue(_ entry: BabyBloomEntry) -> Bool {
        guard let next = entry.nextFeedingTime else { return false }
        return next <= entry.now
    }

    /// Every duration is computed from the ENTRY's moment — the honest clock:
    /// WidgetKit shows each timeline entry at its own minute, so a string
    /// derived from `entry.now` (its date, or the pinned moment on a seeded
    /// run) is minute-accurate by construction, where `Date()` would freeze
    /// at whatever moment the system chose to render.
    ///
    /// No fallback branch for "nothing logged": both call sites gate on
    /// `hasLoggedAFeeding` and render the invitation instead.
    @ViewBuilder
    static func hero(for entry: BabyBloomEntry) -> some View {
        if let next = entry.nextFeedingTime {
            if next > entry.now {
                Text(minutesText(next.timeIntervalSince(entry.now), countdown: true))
            } else {
                Text("widget.time_to_feed".l)
            }
        } else if let last = entry.lastFeedingTime {
            // 12+ months: the app does not predict here, so neither do we.
            Text(elapsedText(entry.now.timeIntervalSince(last)))
        }
    }
}

// MARK: - Start-feeding control

/// What the capsule does. Idle, it starts a feed through `StartFeedingIntent`.
/// While a feed runs, it is a link to the Feeding tab, so a second tap can
/// never start a second feed. Before onboarding it looks idle but only opens
/// the app.
enum WidgetControl: Equatable {
    case start
    case openApp
    case running(since: Date)

    static func state(for entry: BabyBloomEntry) -> WidgetControl {
        if let since = entry.runningFeedStart { return .running(since: since) }
        return entry.hasBaby ? .start : .openApp
    }
}

/// A BBSurface capsule with BBPrimary words (5.6 / 6.2): the one tap target
/// stands apart from the white words around it, which read 4.67:1 at the
/// gradient's lighter end. Visually 36 pt high, with a 44 pt hit area.
struct WidgetFeedControl: View {
    let entry: BabyBloomEntry
    /// `tab.feeding` on the small widget, `button.start_feeding` on the medium.
    let label: String
    /// False on the onboarding showcase: the same look, nothing to tap.
    let isInteractive: Bool
    /// False on the small family: WidgetKit ignores a `Link` there, and the
    /// widget's own `widgetURL` already opens Feeding.
    var linksToFeeding = true

    var body: some View {
        switch WidgetControl.state(for: entry) {
        case .start:
            if isInteractive {
                Button(intent: StartFeedingIntent()) { idle }
                    .buttonStyle(.plain)
            } else {
                idle
            }
        case .openApp:
            linked { idle }
        case .running(let since):
            linked { running(since) }
        }
    }

    @ViewBuilder
    private func linked<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if isInteractive && linksToFeeding {
            Link(destination: DeepLink.url(.feeding)) { content() }
        } else {
            content()
        }
    }

    /// The medium's "Начать кормление" fits the 338 pt widget only a little
    /// smaller, and the SE and 10.2" iPad widgets not at all. ViewThatFits
    /// measures unscaled text, so the steps are explicit: the full label, the
    /// full label at 12 pt, then the small widget's `tab.feeding` — never an
    /// ellipsis. VoiceOver hears what the tap does in every case.
    private var idle: some View {
        ViewThatFits(in: .horizontal) {
            idleCapsule(label, size: 14)
            idleCapsule(label, size: 12)
            idleCapsule("tab.feeding".l, size: 14)
        }
        .foregroundStyle(Color("BBPrimary"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("button.start_feeding".l)
    }

    private func idleCapsule(_ text: String, size: CGFloat) -> some View {
        capsule(fontSize: size) {
            Image(systemName: "play.fill")
                .accessibilityHidden(true)
            Text(text)
        }
    }

    /// No words, only the glyph and the minutes (whole
    /// minutes, never seconds). VoiceOver gets the words the glyph stands for,
    /// as on the Live Activity.
    private func running(_ since: Date) -> some View {
        let title = entry.runningFeedTitle ?? .breast
        let minutes = WidgetCopy.minutesText(entry.now.timeIntervalSince(since))
        return capsule {
            Image(systemName: title.glyph)
            Text(minutes)
                .monospacedDigit()
        }
        .foregroundStyle(Color("BBTextPrimary"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title.key.l), \(minutes)")
    }

    private func capsule<Content: View>(fontSize: CGFloat = 14,
                                        @ViewBuilder _ content: () -> Content) -> some View {
        WidgetCapsule(fontSize: fontSize, content: content)
    }
}

/// The widget's tap target, shared by the feeding and sleep buttons so the two
/// read as one control. Visually 36 pt high, with a 44 pt hit area.
struct WidgetCapsule<Content: View>: View {
    let fontSize: CGFloat
    let content: Content

    init(fontSize: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.fontSize = fontSize
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 6) { content }
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(Capsule().fill(Color("BBSurface")))
            .padding(.vertical, 4)
            .contentShape(Rectangle())
    }
}

// MARK: - Small Widget View
struct BabyBloomSmallWidgetView: View {
    let entry: BabyBloomEntry
    var isInteractive = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if entry.runningFeedStart != nil {
                // The prediction (label AND number) is hidden while a feed runs:
                // "Feeding in 15 min" above a running feed contradicts it, and
                // the capsule below already shows the running minutes.
                Text(entry.babyName)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                // A state, not a number: an empty middle read as a widget that
                // failed to load. The minutes stay in the capsule.
                Text("status.feeding_going".l)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
            } else if entry.hasLoggedAFeeding {
                if let headline = WidgetCopy.headline(for: entry) {
                    Text(headline)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                // White in every state, the due one included: BBAccent over
                // BBGradientEnd measures 2.54:1 (2.82 in dark), and the hero
                // can scale down far enough that the 4.5:1 threshold applies.
                // The changed wording carries the state instead — the same
                // word-not-colour rule DECISIONS.md sets for FeedingAdequacy.
                WidgetCopy.hero(for: entry)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else {
                // The first day is not an error state. The name is what tells
                // the parent this widget is theirs and working.
                Text(entry.babyName)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("widget.log_first_feeding".l)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
            }

            Spacer(minLength: 0)

            // Today's count left this size to make room for the control; it
            // stays on the medium widget.
            WidgetFeedControl(entry: entry, label: "tab.feeding".l,
                              isInteractive: isInteractive, linksToFeeding: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // The small family takes one tap target; the control above is its own.
        .widgetURL(isInteractive ? DeepLink.url(.feeding) : nil)
        .appLanguageEnvironment(LocalizationManager.shared.language)
    }
}

// MARK: - Medium Widget View
struct BabyBloomMediumWidgetView: View {
    let entry: BabyBloomEntry
    var isInteractive = true

    var body: some View {
        Group {
            if entry.rhythmOn {
                withSleepButton
            } else {
                releaseBefore
            }
        }
        .padding(2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // Anything outside the links and the control opens Feeding too.
        .widgetURL(isInteractive ? DeepLink.url(.feeding) : nil)
        .appLanguageEnvironment(LocalizationManager.shared.language)
    }

    /// 1.5.0's widget, drawn unchanged while the 1.6 release is off.
    @ViewBuilder
    private var releaseBefore: some View {
        if entry.hasLoggedAFeeding {
            HStack(alignment: .top, spacing: 20) {
                link(.feeding) {
                    VStack(alignment: .leading, spacing: 4) {
                        feedingColumn
                        Spacer(minLength: 0)
                        Text(entry.babyName)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 0) {
                    lastFeedRow
                    sleepRow
                    Spacer(minLength: 0)
                    control
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            // No split at all here: an invitation reads as one sentence,
            // and a half-empty two-column grid reads as a fault.
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.babyName)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                Text("widget.log_first_feeding".l)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                Spacer(minLength: 0)
                control
                    .frame(maxWidth: 190)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The two columns over a row of two capsules. The name leaves: the
    /// capsule row takes its height, and the gallery still names the widget.
    @ViewBuilder
    private var withSleepButton: some View {
        if entry.hasLoggedAFeeding {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 20) {
                    link(.feeding) {
                        VStack(alignment: .leading, spacing: 4) {
                            feedingColumn
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        // The refusal is about the sleep button, so it takes
                        // the row that is not about sleep.
                        if let refusal = entry.refusal {
                            link(.sleep) {
                                WidgetRefusalLine(reason: refusal)
                                    .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 40, alignment: .leading)
                            }
                            .layoutPriority(1)
                        } else {
                            lastFeedRow
                        }
                        sleepRow
                            .invalidatableContent()
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // 68 + the 44 pt row fill the 112 pt a 148 pt widget holds.
                .frame(minHeight: 56, maxHeight: 68, alignment: .top)
                Spacer(minLength: 0)
                capsuleRow
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.babyName)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                // No last-feed row here to give way, so the refusal takes
                // the invitation's place for its two minutes.
                if let refusal = entry.refusal {
                    WidgetRefusalLine(reason: refusal)
                } else {
                    Text("widget.log_first_feeding".l)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                }
                Spacer(minLength: 0)
                capsuleRow
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Outside the top areas' links: a link around a button would take its tap.
    private var capsuleRow: some View {
        HStack(spacing: 8) {
            control
            WidgetSleepControl(entry: entry, isInteractive: isInteractive)
        }
    }

    @ViewBuilder
    private var feedingColumn: some View {
        // No prediction while a feed runs, as on the small
        // widget: the capsule carries the running minutes.
        if entry.runningFeedStart == nil {
            if let headline = WidgetCopy.headline(for: entry) {
                Text(headline)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
            }
            // See the small widget: the due state is carried by
            // the wording, not by a tint that fails contrast.
            WidgetCopy.hero(for: entry)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if WidgetCopy.isDue(entry), let due = entry.nextFeedingTime {
                overdueLine(due)
            }
        } else {
            // The hero's place holds the state, never a
            // number: the capsule carries the minutes.
            Text("status.feeding_going".l)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
    }

    /// At 12+ months the hero IS the elapsed feed time, so this row would
    /// print the same fact twice in two different formats. Sleep is the
    /// column's content there. Hidden too while a feed runs: the capsule
    /// already shows its minutes (one fact, once).
    @ViewBuilder
    private var lastFeedRow: some View {
        if entry.nextFeedingTime != nil, entry.runningFeedStart == nil,
           let last = entry.lastFeedingTime {
            link(.feeding) {
                statRow(icon: "heart.fill", title: "widget.last_feed".l) {
                    Text(WidgetCopy.elapsedText(entry.now.timeIntervalSince(last)))
                }
            }
            .layoutPriority(1)
        }
    }

    private var sleepRow: some View {
        link(.sleep) {
            statRow(icon: "moon.fill",
                    title: entry.isAsleep ? "widget.sleeping".l : "tab.sleep".l) {
                sleepValue
            }
        }
        .layoutPriority(1)
    }

    private var control: some View {
        WidgetFeedControl(entry: entry, label: "button.start_feeding".l, isInteractive: isInteractive)
    }

    /// A tap area per section. Off on the onboarding showcase,
    /// where a link would leave onboarding for a tab that is not there yet.
    @ViewBuilder
    private func link<Content: View>(_ destination: DeepLink.Destination,
                                     @ViewBuilder _ content: () -> Content) -> some View {
        if isInteractive {
            Link(destination: DeepLink.url(destination)) { content() }
        } else {
            content()
        }
    }

    /// The overdue state: the same, plus how long overdue, in whole minutes
    /// (whole days from 48 hours). Hidden for
    /// the first partial minute — "Просрочено на 0 мин" would undercut the
    /// hero that just said it is time.
    @ViewBuilder
    private func overdueLine(_ due: Date) -> some View {
        let overdue = entry.now.timeIntervalSince(due)
        if overdue >= 60 {
            HStack(spacing: 4) {
                Text("widget.overdue_by".l)
                Text(WidgetCopy.elapsedText(overdue))
            }
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    /// A running sleep advances with the per-minute entries; a finished one
    /// has a fixed length and the string baked at fetch time is still true.
    @ViewBuilder
    private var sleepValue: some View {
        if entry.isAsleep, let started = entry.sleepStartTime {
            Text(WidgetCopy.minutesText(entry.now.timeIntervalSince(started)))
        } else {
            Text(entry.lastSleepDuration ?? "—")
        }
    }

    /// Up to 40 pt high, down to 30 on the smallest medium widgets (SE: 148 pt,
    /// a 10.2" iPad: 141). The rows have layout priority, so the stack sets the
    /// control's 44 pt aside first and splits the rest between them; a fixed
    /// 40 pushed the column 5–19 pt past those widgets' margins.
    private func statRow<Value: View>(icon: String, title: String,
                                      @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                value()
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 40, alignment: .leading)
        .contentShape(Rectangle())
    }
}
