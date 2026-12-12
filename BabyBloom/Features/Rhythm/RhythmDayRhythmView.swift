import SwiftUI

/// Day Rhythm: for a Premium parent how close each full day came to the
/// baby's own usual day, as a month calendar (a list from AX1), with the
/// note of the last days and the week's cards; for a free or lapsed parent
/// one locked card; nothing while the entitlement is not known.
struct RhythmDayRhythmView: View {
    let premium: Bool?
    /// nil until the first read.
    let snapshot: DayRhythmContent.Snapshot?
    let onUnlock: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            switch premium {
            case false?:
                BBLockedCard(title: "rhythm.day_rhythm.name".l, teaser: "rhythm.day_rhythm.locked_teaser".l,
                             onUnlock: onUnlock)
                    .accessibilityIdentifier("rhythm.day_rhythm.locked")
                    .transition(.opacity)
            case true?:
                if let snapshot {
                    DayRhythmPart(snapshot: snapshot)
                        .transition(.opacity)
                }
            case nil:
                EmptyView()
            }
        }
        // A purchase or a restore brings the part in without a relaunch; the
        // reading lands an update after the answer, so its arrival fades too.
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: premium)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: snapshot == nil)
    }
}

/// The part itself, in the order of the screen.
private struct DayRhythmPart: View {
    let snapshot: DayRhythmContent.Snapshot

    @State private var review: DayRhythmContent.Review?
    @State private var showsAbout = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let note = snapshot.reading.chronic {
                DayRhythmChronicNote(note: note)
                    .padding(.bottom, BBTheme.Spacing.md)
            }
            DayRhythmText.label("rhythm.day_rhythm.key".l)
                .accessibilityIdentifier("rhythm.day_rhythm.key_line")
            if snapshot.showsMoreDays {
                DayRhythmText.label(PluralFamily.dayRhythmMoreDays.text(snapshot.daysToLog))
                    .padding(.top, BBTheme.Spacing.xs)
                    .accessibilityIdentifier("rhythm.day_rhythm.more_days")
            }
            Group {
                if snapshot.hasFigure {
                    DayRhythmCalendar(snapshot: snapshot) { review = $0 }
                } else {
                    notEnough
                }
            }
            .padding(.top, BBTheme.Spacing.sm)
            if !snapshot.reading.patterns.isEmpty {
                patterns.padding(.top, BBTheme.Spacing.lg)
            }
            aboutRow.padding(.top, BBTheme.Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rhythm.day_rhythm")
        .sheet(item: $review) { DayRhythmReviewSheet(review: $0) }
        .sheet(isPresented: $showsAbout) { DayRhythmAboutSheet() }
    }

    private var notEnough: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text("rhythm.not_enough_title".l)
                .font(DayRhythmText.action)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(PluralFamily.dayRhythmNotEnoughBody.text(snapshot.daysToLog))
                .font(DayRhythmText.text)
                .foregroundStyle(BBTheme.Colors.textSecondary)
        }
        .wordFitTypesetting()
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rhythm.day_rhythm.not_enough")
    }

    private var patterns: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            BBSectionHeader(title: "planhint.week_row")
                .accessibilityIdentifier("rhythm.day_rhythm.patterns")
            ForEach(snapshot.reading.patterns, id: \.keyStem) { card in
                VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                    Text("rhythm.pattern.\(card.keyStem)_title".l)
                        .font(DayRhythmText.action)
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("rhythm.pattern.\(card.keyStem)_body".l)
                        .font(DayRhythmText.text)
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                }
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .bbCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("rhythm.day_rhythm.pattern.\(card.kind.identifier)")
            }
        }
    }

    private var aboutRow: some View {
        DayRhythmAboutRow { showsAbout = true }
            .accessibilityIdentifier("rhythm.day_rhythm.about")
    }
}

/// The note of the last days: the notice card's faces and card, with no
/// control and no stored state; it is there while the run holds.
private struct DayRhythmChronicNote: View {
    let note: DayRhythm.ChronicNote

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            BBSteppedText("rhythm.chronic.\(note.keyStem)_title".l, face: .noticeTitle)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            BBSteppedText("rhythm.chronic.\(note.keyStem)_body".l, face: .noticeText)
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .bbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rhythm.day_rhythm.chronic")
    }
}

/// "About Day Rhythm": one whole-row button in its own card.
struct DayRhythmAboutRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("rhythm.day_rhythm.how_title".l)
                .font(DayRhythmText.action)
                .foregroundStyle(BBTheme.Colors.primary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(BBScaleButtonStyle())
        .bbCard()
    }
}

// MARK: - The calendar

private struct DayRhythmCalendar: View {
    let snapshot: DayRhythmContent.Snapshot
    let onOpen: (DayRhythmContent.Review) -> Void

    /// nil is the current month: the calendar opens on it every time, and
    /// the month shown is never stored.
    @State private var shown: Date?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var calendar: Calendar { LocalizationManager.shared.language.calendar }

    /// The month shown, kept inside the reach when a new reading moves it.
    private var month: Date {
        guard let shown, snapshot.months.contains(shown) else { return snapshot.months.last! }
        return shown
    }

    private var index: Int { snapshot.months.firstIndex(of: month) ?? snapshot.months.count - 1 }
    private var listForm: Bool { typeSize >= .accessibility1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            monthRow
            Group {
                if listForm {
                    list
                } else {
                    VStack(spacing: 0) {
                        weekdays.padding(.top, BBTheme.Spacing.sm)
                        grid.padding(.top, BBTheme.Spacing.xs)
                        key.padding(.top, BBTheme.Spacing.md)
                    }
                }
            }
            .id(month)
            .transition(.opacity)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: month)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bbCard()
    }

    private var monthRow: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(month.formatted(LocalizationManager.shared.language.dateFormat.month(.wide).year()))
                .font(DayRhythmText.action)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("rhythm.day_rhythm.month")
            monthButton("chevron.backward", label: "rhythm.day_rhythm.prev_month_a11y",
                        id: "rhythm.day_rhythm.month.previous", to: index - 1)
            monthButton("chevron.forward", label: "rhythm.day_rhythm.next_month_a11y",
                        id: "rhythm.day_rhythm.month.next", to: index + 1)
        }
    }

    private func monthButton(_ symbol: String, label: String, id: String, to target: Int) -> some View {
        let enabled = snapshot.months.indices.contains(target)
        return Button {
            shown = snapshot.months[target]
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(enabled ? BBTheme.Colors.primary : BBTheme.Colors.textSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label.l)
        .accessibilityIdentifier(id)
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(Array(DayRhythmContent.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(maxWidth: .infinity, minHeight: 13)
            }
        }
        // Each date says its weekday.
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let places = Array(repeating: Date?.none, count: DayRhythmContent.leadingPlaces(of: month, calendar: calendar))
            + DayRhythmContent.dates(of: month, calendar: calendar).map { Optional($0) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.offset) { _, date in
                if let date {
                    cell(date)
                } else {
                    Color.clear.frame(height: BBRhythmDayCell.height).accessibilityHidden(true)
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ date: Date) -> some View {
        let state = snapshot.state(of: date)
        let look: BBRhythmDayCell.Look = switch state {
        case .figure(let figure): .band(figure.band)
        case .notFull, .tooFew: .plain
        case .today: .today
        case .later: .later
        }
        let view = BBRhythmDayCell(day: calendar.component(.day, from: date), look: look)
        if let review = snapshot.reading(of: date).flatMap(DayRhythmContent.review) {
            Button { onOpen(review) } label: { view }
                .buttonStyle(BBScaleButtonStyle())
                .modifier(DateAccessibility(date: date, state: state))
        } else if state == .later {
            view.accessibilityHidden(true)
        } else {
            view.modifier(DateAccessibility(date: date, state: state))
        }
    }

    private var key: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            ForEach(Array(DayRhythmText.bands.enumerated()), id: \.offset) { _, band in
                HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
                    BBRhythmSwatch(band: band, size: 20)
                        .bbCentredOnFirstLine(size: 13, relativeTo: .footnote)
                    Text(band.words)
                        .font(DayRhythmText.label)
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .wordFitTypesetting()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Each cell says its label.
        .accessibilityHidden(true)
        .accessibilityIdentifier("rhythm.day_rhythm.key")
    }

    // MARK: The list form

    private var list: some View {
        let dates = DayRhythmContent.listDates(of: month, today: snapshot.today, calendar: calendar)
        return VStack(spacing: 0) {
            ForEach(Array(dates.enumerated()), id: \.element) { offset, date in
                if offset > 0 { Divider() }
                listRow(date)
            }
        }
        .padding(.top, BBTheme.Spacing.sm)
    }

    @ViewBuilder
    private func listRow(_ date: Date) -> some View {
        let state = snapshot.state(of: date)
        let review = snapshot.reading(of: date).flatMap(DayRhythmContent.review)
        let row = HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
            Group {
                if let band = state.band {
                    BBRhythmSwatch(band: band, size: 28)
                } else {
                    Color.clear.frame(width: 28, height: 28)
                }
            }
            .bbCentredOnFirstLine(size: 15, relativeTo: .body)
            VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                Text(RhythmDayText.fullDate(date))
                    .font(DayRhythmText.text)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                Text(state.shown)
                    .font(DayRhythmText.label)
                    .foregroundStyle(state.band == nil ? BBTheme.Colors.textSecondary : BBTheme.Colors.textPrimary)
            }
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if review != nil {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .bbCentredOnFirstLine(size: 15, relativeTo: .body)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, BBTheme.Spacing.sm)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        if let review {
            Button { onOpen(review) } label: { row }
                .buttonStyle(BBScaleButtonStyle())
                .modifier(DateAccessibility(date: date, state: state))
        } else {
            row.modifier(DateAccessibility(date: date, state: state))
        }
    }
}

/// A date as one element: the full date, then its state; a button's hint
/// where it opens the review.
private struct DateAccessibility: ViewModifier {
    let date: Date
    let state: DayRhythmContent.DateState

    func body(content: Content) -> some View {
        let opens = state.band != nil
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(RhythmDayText.fullDate(date))
            .accessibilityValue(state.spoken)
            .accessibilityHint(opens ? "rhythm.day_rhythm.cell_hint_a11y".l : "")
            .accessibilityAddTraits(opens ? .isButton : [])
            .accessibilityIdentifier("rhythm.day_rhythm.day.\(RhythmDayText.identifier(date))")
    }
}

/// The part's three type faces.
enum DayRhythmText {
    /// The key's order: the order of the cells' table.
    static let bands: [DayRhythm.Band] = [.close, .littleDifferent, .noticeablyDifferent]

    /// 15 semibold rounded relative to `.body`.
    static var action: Font { BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold) }
    /// 15 regular rounded relative to `.body`.
    static var text: Font { BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular) }
    /// 13 regular rounded relative to `.footnote`.
    static var label: Font { BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular) }

    /// A line in label type and the secondary colour, wrapping with no limit.
    @MainActor static func label(_ text: String) -> some View {
        Text(text)
            .font(label)
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
