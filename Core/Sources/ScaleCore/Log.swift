import Foundation

/// A day without a time or a time zone, counted from Monday 1 January 2001.
public struct Day: Hashable, Comparable, Identifiable, Sendable {
    public let number: Int
    public var id: Int { number }
    public init(_ number: Int) { self.number = number }
    public init(_ date: Date, in zone: TimeZone = .current) {
        number = Int(((date.timeIntervalSinceReferenceDate + Double(zone.secondsFromGMT(for: date))) / 86400).rounded(.down))
    }
    public static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    public static func - (a: Day, b: Day) -> Int { a.number - b.number }
    public func adding(_ days: Int) -> Day { Day(number + days) }
    /// 0 for Monday.
    public var weekday: Int { ((number % 7) + 7) % 7 }
    /// At noon, so that a clock change doesn't matter.
    public var date: Date { time(minutes: 12 * 60) }
    public func time(minutes: Int, in zone: TimeZone = .current) -> Date {
        let utc = Date(timeIntervalSinceReferenceDate: Double(number) * 86400 + Double(minutes) * 60)
        let guess = utc.addingTimeInterval(-Double(zone.secondsFromGMT(for: utc)))
        return utc.addingTimeInterval(-Double(zone.secondsFromGMT(for: guess)))
    }
}

/// One weight, as Apple Health has it.
public struct Entry: Hashable, Identifiable, Sendable {
    public let id: UUID, date: Date, kilos: Double, source: String
    /// Saved by this app. Apple Health doesn't let it change the others.
    public let mine: Bool
    public init(id: UUID = UUID(), date: Date, kilos: Double, source: String = "Vibe Scale", mine: Bool = true) {
        self.id = id; self.date = date; self.kilos = kilos; self.source = source; self.mine = mine
    }
}

/// The line through the weights. Happy Scale doesn't publish its formula, so this one was fitted to what it shows:
/// within 0.1 kg of it on every day compared.
enum Smooth {
    static let level = 0.24, slope = 0.06, later = 0.4, ahead = 21

    /// One value per day in, one out.
    static func line(_ days: [Double]) -> [Double] {
        guard let first = days.first else { return [] }
        // Forward: where the weight is and where it's heading, so that it doesn't lag behind.
        var at = first, pace = 0.0, forward = [(at: at, pace: pace)]
        for w in days.dropFirst() {
            let expected = at + pace, now = expected + level * (w - expected)
            pace += slope * (now - at - pace); at = now
            forward.append((at, pace))
        }
        // Then each day is averaged with what the three weeks after it say about it.
        return forward.indices.map { i in
            var sum = forward[i].at, parts = 1.0
            for j in i + 1..<max(i + 1, min(forward.count, i + 1 + ahead)) { sum += later * (forward[j].at - forward[j].pace * Double(j - i)); parts += later }
            return sum / parts
        }
    }
}

/// Every weight, one per day, with its average.
public struct Log: Sendable {
    public struct Row: Identifiable, Sendable {
        public let day: Day, entry: Entry, average: Double
        /// How fast the average moves, in kg a week, over the last two weeks.
        public let rhythm: Double?
        public var id: Int { day.number }
    }
    /// Newest first.
    public let rows: [Row]
    /// By day, from `first` to `last`. No average in a gap of more than a month.
    public let first: Day, last: Day
    private let weights: [Double?], averages: [Double?]
    /// Where the chart starts: after the last gap of more than half a year.
    public let chartStart: Day

    static let longestGap = 31, forgotten = 183

    public init(_ entries: [Entry]) {
        var byDay: [Day: Entry] = [:]
        for e in entries { let d = Day(e.date); if let old = byDay[d], old.date > e.date { continue }; byDay[d] = e }
        let days = byDay.keys.sorted()
        guard let first = days.first, let last = days.last else {
            rows = []; weights = []; averages = []; first = Day(0); last = Day(-1); chartStart = Day(0)
            return
        }
        self.first = first; self.last = last
        var weights = [Double?](repeating: nil, count: last - first + 1), averages = weights
        for (d, e) in byDay { weights[d - first] = e.kilos }
        // Smoothed in one go between long gaps, with a straight line across the days without a weight.
        var start = first, piece: [Double] = [], from = first
        func close() { for (i, v) in Smooth.line(piece).enumerated() { averages[from - first + i] = v } }
        for (i, d) in days.enumerated() {
            let now = byDay[d]!.kilos
            if i > 0 {
                let gap = d - days[i - 1], before = byDay[days[i - 1]]!.kilos
                if gap > Self.forgotten { start = d }
                if gap > Self.longestGap { close(); piece = []; from = d }
                else { for k in 1..<max(gap, 1) { piece.append(before + (now - before) * Double(k) / Double(gap)) } }
            }
            piece.append(now)
        }
        close()
        self.weights = weights; self.averages = averages; chartStart = start
        rows = days.reversed().map { d in
            let i = d - first, now = averages[i]!
            return Row(day: d, entry: byDay[d]!, average: now, rhythm: i >= 14 ? averages[i - 14].map { (now - $0) / 2 } : nil)
        }
    }

    public func weight(_ d: Day) -> Double? { weights.indices.contains(d - first) ? weights[d - first] : nil }
    public func average(_ d: Day) -> Double? { averages.indices.contains(d - first) ? averages[d - first] : nil }

    /// The average at a place between two days, for the edge of the chart.
    public func average(at x: Double) -> Double? {
        let i = Int(x.rounded(.down)), t = x - Double(i)
        guard let a = average(Day(i)) else { return average(Day(i + 1)) }
        guard let b = average(Day(i + 1)) else { return a }
        return a + (b - a) * t
    }

    /// The lowest and highest weight to show between two places. Those just outside count a little,
    /// so the scale glides as you swipe instead of jumping when a dot comes in.
    public func span(from a: Double, to b: Double, dots: Bool) -> ClosedRange<Double>? {
        let margin = max(1, (b - a) * 0.12)
        var low = Double.infinity, high = -Double.infinity
        for (edge, inside) in [(a, a...b), (b, a...b)] where inside.contains(edge) { if let v = average(at: edge) { low = min(low, v); high = max(high, v) } }
        let from = max(Int((a - margin).rounded(.up)), first.number), to = min(Int((b + margin).rounded(.down)), last.number)
        guard from <= to else { return low <= high ? low...high : nil }
        for i in from...to {
            let x = Double(i), out = max(a - x, x - b, 0), pull = 1 - out / margin
            let anchor = out > 0 ? average(at: x < a ? a : b) : nil
            for v in [average(Day(i)), dots ? weight(Day(i)) : nil] {
                guard let v else { continue }
                if out > 0 {
                    guard let anchor else { continue }
                    let w = anchor + (v - anchor) * pull
                    low = min(low, w); high = max(high, w)
                } else { low = min(low, v); high = max(high, v) }
            }
        }
        return low <= high ? low...high : nil
    }

    /// A weight this far from the latest average is probably misread. Only says so if that average is recent.
    public func isOdd(_ kilos: Double, on day: Day) -> Bool {
        guard let r = rows.first, day - r.day <= 31 else { return false }
        return abs(kilos - r.average) > 2
    }
}

/// The days to be reminded on: not today once it's weighed or too late.
public enum Reminder {
    public static func days(from now: Date, minutes: Int, weighed: Bool, count: Int = 30) -> [Day] {
        let today = Day(now)
        return (0..<count).map(today.adding).filter { $0 != today || (!weighed && today.time(minutes: minutes) > now) }
    }
}

public enum Typed {
    /// What was typed, with a comma or a point.
    public static func kilos(_ text: String) -> Double? {
        guard let v = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")), (20...300).contains(v) else { return nil }
        return (v * 10).rounded() / 10
    }
}
