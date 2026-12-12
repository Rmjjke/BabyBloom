import Foundation

/// The half of a 12-hour clock a typed time is in.
enum TypedTimeHalf: Sendable, Equatable {
    case am, pm

    init(minutes: Int) { self = minutes < 12 * 60 ? .am : .pm }
}

/// What the number pad has typed into a time field: up to four digits.
///
/// At focus the field's whole value is taken, so the first digit replaces it
/// and Delete empties the entry; a wrong entry that stays takes its digits the
/// same way, and the next digit starts again.
struct TypedTimeDigits: Equatable, Sendable {
    private(set) var text = ""
    private(set) var taken = true

    var isEmpty: Bool { text.isEmpty }

    mutating func append(_ digit: Character) {
        guard digit.isASCII, digit.isNumber else { return }
        if taken {
            text = ""
            taken = false
        }
        // A fifth digit does nothing: four are a whole hour and minute.
        guard text.count < 4 else { return }
        text.append(digit)
    }

    mutating func deleteLast() {
        if taken {
            text = ""
            taken = false
        } else if !text.isEmpty {
            text.removeLast()
        }
    }

    /// After a wrong end: the digits stay on show, and the next one replaces them.
    mutating func take() { taken = true }
}

/// How typed digits read as an hour and minute (the design's table):
/// one digit is the hour; two are the hour up to 23, else the hour and the
/// tens of minutes ("24" is 2:40); three are h:mm; four hh:mm.
enum TypedTimeReading {
    enum Read: Equatable, Sendable {
        /// Nothing typed and no half changed: the value stays.
        case empty
        case time(minutes: Int)
        /// An hour over 23 or minutes over 59.
        case notATime
    }

    /// The hour's and the minute's typed digits, before any check.
    static func parts(_ digits: String) -> (hour: String, minute: String)? {
        let d = Array(digits)
        switch d.count {
        case 1: return (String(d), "")
        case 2: return Int(String(d))! <= 23 ? (String(d), "") : (String(d[0]), String(d[1]))
        case 3: return (String(d[0]), String(d[1...2]))
        case 4: return (String(d[0...1]), String(d[2...3]))
        default: return nil
        }
    }

    /// The time an end gives. On a 12-hour clock an hour of 1 to 12 takes
    /// `half`; 0 is 12 AM and 13 to 23 are after noon. With nothing typed, a
    /// half other than `value`'s is an entry of its own: the value in that half.
    static func read(_ digits: String, twelveHour: Bool, half: TypedTimeHalf, value: Int) -> Read {
        guard let parts = parts(digits) else {
            guard twelveHour, half != TypedTimeHalf(minutes: value) else { return .empty }
            return .time(minutes: (value + 12 * 60) % (24 * 60))
        }
        let hour = Int(parts.hour)!
        let minute = Int(parts.minute.padding(toLength: 2, withPad: "0", startingAt: 0))!
        guard hour <= 23, minute <= 59 else { return .notATime }
        guard twelveHour, (1...12).contains(hour) else { return .time(minutes: hour * 60 + minute) }
        let hour24 = (hour % 12) + (half == .pm ? 12 : 0)
        return .time(minutes: hour24 * 60 + minute)
    }

    /// The half a 12-hour bar moves to as the digits are read: 0 is AM, 13
    /// to 23 PM; otherwise the bar keeps its half.
    static func half(for digits: String, current: TypedTimeHalf) -> TypedTimeHalf {
        guard let parts = parts(digits), let hour = Int(parts.hour) else { return current }
        if hour == 0 { return .am }
        if (13...23).contains(hour) { return .pm }
        return current
    }

    /// My schedule's grid: 1 and 2 down, 3 and 4 up, and the last minutes of
    /// the day to 23:55, the last time the grid has.
    static func round(_ minutes: Int, step: Int) -> Int {
        guard step > 1 else { return minutes }
        let rest = minutes % step
        let rounded = rest * 2 < step ? minutes - rest : minutes - rest + step
        return min(rounded, 24 * 60 - step)
    }

    /// The preview while typing: what an end now would give, in the locale's
    /// pattern, as runs of typed digits and filled-in parts. Digits that are
    /// no time yet ("193") are shown as typed in the same pattern.
    static func preview(_ digits: String, twelveHour: Bool, half: TypedTimeHalf,
                        locale: Locale) -> [(text: String, typed: Bool)] {
        guard let parts = parts(digits) else { return [] }
        let hour = Int(parts.hour)!
        let minute = Int(parts.minute.padding(toLength: 2, withPad: "0", startingAt: 0))!
        let shownHalf = Self.half(for: digits, current: half)
        let pattern = Pattern(locale: locale, half: shownHalf)

        var hourText: String
        if hour <= 23 && minute <= 59 {
            let shown = twelveHour ? (hour % 12 == 0 ? 12 : hour % 12) : hour
            hourText = String(shown)
        } else {
            hourText = parts.hour
        }
        if pattern.paddedHour && hourText.count < 2 { hourText = "0" + hourText }
        let typedHour = min(parts.hour.count, hourText.count)
        let hourRuns = [(String(hourText.dropLast(typedHour)), false), (String(hourText.suffix(typedHour)), true)]
        let minuteRuns = [(parts.minute, true),
                          (String(repeating: "0", count: 2 - parts.minute.count), false)]
        return merge(pattern.before + hourRuns + [(pattern.between, false)] + minuteRuns + [(pattern.after, false)])
    }

    /// Runs of equal kind joined, empty ones dropped.
    private static func merge(_ runs: [(String, Bool)]) -> [(text: String, typed: Bool)] {
        var merged: [(text: String, typed: Bool)] = []
        for (text, typed) in runs where !text.isEmpty {
            if let last = merged.last, last.typed == typed {
                merged[merged.count - 1].text += text
            } else {
                merged.append((text, typed))
            }
        }
        return merged
    }

    /// The locale's short time cut around its two digit runs, read off a
    /// formatted reference time: 11:58 in the morning, or 23:58 for PM, so
    /// the half's symbol sits where the locale puts it.
    private struct Pattern {
        var before: [(String, Bool)] = []
        var between = ""
        var after = ""
        var paddedHour = false

        init(locale: Locale, half: TypedTimeHalf) {
            let style = SupportedLanguage.dateFormat(locale: locale).hour().minute()
            let text = Self.reference(hour: half == .am ? 11 : 23, minute: 58).formatted(style)
            let runs = Self.digitRuns(text)
            guard runs.count >= 2 else { return }
            before = [(String(text[..<runs[0].lowerBound]), false)]
            between = String(text[runs[0].upperBound..<runs[1].lowerBound])
            after = String(text[runs[1].upperBound...])
            let one = Self.reference(hour: 1, minute: 2).formatted(style)
            paddedHour = Self.digitRuns(one).first.map { one[$0].count == 2 } ?? false
        }

        /// A time on a fixed day in the style's own zone, so no zone moves it.
        private static func reference(hour: Int, minute: Int) -> Date {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            return calendar.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: hour, minute: minute))!
        }

        private static func digitRuns(_ text: String) -> [Range<String.Index>] {
            var runs: [Range<String.Index>] = []
            var start: String.Index?
            for index in text.indices {
                if text[index].isASCII && text[index].isNumber {
                    if start == nil { start = index }
                } else if let open = start {
                    runs.append(open..<index)
                    start = nil
                }
            }
            if let open = start { runs.append(open..<text.endIndex) }
            return runs
        }
    }
}

/// A time of day on a chosen day, as a clock shows it.
enum TypedTimeDay {
    /// The moment `minutes` after midnight on `day`'s date, or nil where the
    /// clock skips that time (the hour a summer-time change jumps over). A
    /// time the clock shows twice is the first.
    static func date(on day: Date, minutes: Int, calendar: Calendar) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = minutes / 60
        components.minute = minutes % 60
        guard let found = calendar.date(from: components),
              calendar.dateComponents([.year, .month, .day, .hour, .minute], from: found) == components
        else { return nil }
        // The first of two: an hour earlier shows the same wall time where the clock fell back.
        let earlier = found.addingTimeInterval(-3600)
        let back = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: earlier)
        return back == components ? earlier : found
    }

    /// Minutes after midnight that `date` shows.
    static func minutes(of date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return components.hour! * 60 + components.minute!
    }
}
