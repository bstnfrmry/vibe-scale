import Foundation
import Testing
@testable import ScaleCore

private func log(_ days: [Int: Double]) -> Log { Log(days.map { Entry(date: Day($0.key).date, kilos: $0.value) }) }
private func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }

@Test func days() throws {
    let paris = try #require(TimeZone(identifier: "Europe/Paris"))
    #expect(Day(0).weekday == 0)
    let iso = ISO8601DateFormatter()
    let late = try #require(iso.date(from: "2026-12-31T22:59:00Z")), next = try #require(iso.date(from: "2026-12-31T23:00:00Z"))
    #expect(Day(next, in: paris) - Day(late, in: paris) == 1)
    #expect(Day(late, in: paris).weekday == 3)      // a Thursday
    // Eight in the morning, also on the days the clocks change.
    for (day, eight) in [("2026-03-29T10:00:00Z", "2026-03-29T06:00:00Z"), ("2026-10-25T10:00:00Z", "2026-10-25T07:00:00Z"), ("2026-07-01T10:00:00Z", "2026-07-01T06:00:00Z")] {
        #expect(Day(iso.date(from: day)!, in: paris).time(minutes: 480, in: paris) == iso.date(from: eight))
    }
}

@Test func averages() {
    // A steady weight stays put, and a steady loss is followed without lagging.
    #expect(near(log(Dictionary(uniqueKeysWithValues: (100...150).map { ($0, 80) })).average(Day(125)), 80))
    let l = log(Dictionary(uniqueKeysWithValues: (0...200).map { ($0, 100 - Double($0) * 0.1) }))
    #expect(abs(l.average(Day(200))! - 80) < 0.02 && abs(l.average(Day(150))! - 85) < 0.02)
    #expect(abs(l.rows.first!.rhythm! + 0.7) < 0.02)
    #expect(l.rows.first?.day == Day(200) && l.rows.last?.rhythm == nil)
}

@Test func oneOddDayMovesItALittle() {
    var days = Dictionary(uniqueKeysWithValues: (0...60).map { ($0, 80.0) })
    days[60] = 79
    let l = log(days)
    #expect(abs(l.average(Day(60))! - 79.76) < 1e-9 && l.average(Day(58))! > 79.9)
}

@Test func gaps() {
    let l = log([100: 80, 120: 79, 170: 78, 400: 76, 401: 76])
    #expect(l.average(Day(110)).map { $0 > 79 && $0 < 80 } == true)
    #expect(l.average(Day(145)) == nil)             // more than a month
    #expect(l.weight(Day(110)) == nil)
    #expect(l.chartStart == Day(400))
    #expect(l.rows.count == 5)
}

/// What Happy Scale showed for the same weights. Private, so it's only there on my Mac.
private let happy = URL(filePath: #filePath).appending(path: "../../../../brief/happy-scale.csv").standardizedFileURL
@Test(.enabled(if: FileManager.default.fileExists(atPath: happy.path))) func closeToHappyScale() throws {
    let iso = ISO8601DateFormatter()
    let rows = try String(contentsOf: happy, encoding: .utf8).split(separator: "\n").map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
    let l = Log(rows.map { Entry(date: Day(iso.date(from: $0[0] + "T12:00:00Z")!, in: .gmt).date, kilos: Double($0[1])!) })
    var same = 0, seen = 0
    for r in rows where !r[2].isEmpty {
        let day = Day(iso.date(from: r[0] + "T12:00:00Z")!, in: .gmt), mine = try #require(l.rows.first { $0.day == day })
        let average = (mine.average * 10).rounded() / 10, rhythm = (mine.rhythm! * 10).rounded() / 10
        #expect(abs(average - Double(r[2])!) < 0.11, "\(r[0])"); #expect(abs(rhythm - Double(r[3])!) < 0.21, "\(r[0])")
        seen += 1; if abs(rhythm - Double(r[3])!) < 0.01, abs(average - Double(r[2])!) < 0.01 { same += 1 }
    }
    print("Same as Happy Scale on both numbers:", same, "of", seen)
}

@Test func latestOfTheDayCounts() {
    let d = Day(100).date
    #expect(Log([Entry(date: d.addingTimeInterval(60), kilos: 80), Entry(date: d, kilos: 90)]).weight(Day(100)) == 80)
    #expect(Log([]).rows.isEmpty && Log([]).span(from: 0, to: 30, dots: true) == nil && Log([]).average(Day(0)) == nil)
}

@Test func theScaleGlides() throws {
    var days = Dictionary(uniqueKeysWithValues: (0...200).map { ($0, 80 + sin(Double($0) / 9)) })
    days[100] = 86
    let l = log(days)
    var before: ClosedRange<Double>?
    for i in 0...4000 {
        let a = 20 + Double(i) * 0.03, s = try #require(l.span(from: a, to: a + 31, dots: true))
        if let b = before { #expect(abs(s.upperBound - b.upperBound) < 0.1 && abs(s.lowerBound - b.lowerBound) < 0.1) }
        for x in Int(a.rounded(.up))...Int(a + 31) { #expect(s.contains(l.weight(Day(x))!)) }
        before = s
    }
}

@Test func oddWeights() {
    let l = log([100: 80, 101: 80, 102: 80])
    #expect(l.isOdd(88, on: Day(103)) && l.isOdd(77.9, on: Day(103)) && !l.isOdd(81.9, on: Day(103)))
    #expect(!l.isOdd(88, on: Day(200)) && !log([:]).isOdd(88, on: Day(1)))
}

@Test func reminders() {
    let today = Day(9000), early = today.time(minutes: 420), late = today.time(minutes: 500)
    #expect(Reminder.days(from: early, minutes: 480, weighed: false).first == today)
    #expect(Reminder.days(from: early, minutes: 480, weighed: true).first == today.adding(1))
    #expect(Reminder.days(from: late, minutes: 480, weighed: false).first == today.adding(1))
}

@Test func typing() {
    #expect(Typed.kilos("80,14") == 80.1 && Typed.kilos(" 80.4") == 80.4)
    #expect(Typed.kilos("8") == nil && Typed.kilos("804") == nil && Typed.kilos("x") == nil && Typed.kilos("nan") == nil)
}
