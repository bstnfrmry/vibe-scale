import ScaleCore
import SwiftUI

enum Window: Int, CaseIterable, Identifiable {
    case one = 31, three = 92, six = 183, twelve = 365
    var id: Int { rawValue }
    var title: String { switch self { case .one: "1 month"; case .three: "3 months"; case .six: "6 months"; case .twelve: "12 months" } }
    var short: String { switch self { case .one: "1 mo"; case .three: "3 mo"; case .six: "6 mo"; case .twelve: "12 mo" } }
}

/// The weight over time. An empty scroll view does the swiping, and the chart is drawn for where it is.
struct ChartView: View {
    let log: Log, today: Day
    @AppStorage("window") private var window = Window.one
    @State private var position = ScrollPosition(edge: .trailing)
    /// The day at the right edge.
    @State private var end: Double?
    @State private var picked: Day?
    private let height = 330.0

    /// Half a day of air after the last dot.
    private var newest: Double { Double(max(today, log.last).number) + 0.7 }
    private var length: Double { max(Double(window.rawValue), newest - Double(log.chartStart.number) + 0.7) }
    private var right: Double { min(end ?? newest, newest) }

    var body: some View {
        VStack(spacing: 14) {
            Picker("Months", selection: $window) { ForEach(Window.allCases) { Text($0.short).tag($0).accessibilityLabel($0.title) } }.pickerStyle(.segmented)
            caption
            GeometryReader { g in
                let perDay = g.size.width / Double(window.rawValue)
                Canvas { c, size in draw(&c, size, perDay) }
                    .overlay {
                        ScrollView(.horizontal) {
                            Color.clear.frame(width: length * perDay, height: height).contentShape(.rect)
                                .onTapGesture { p in
                                    let day = Day(Int((newest - length + p.x / perDay).rounded()))
                                    picked = picked == day || log.average(day) == nil ? nil : day
                                }
                        }
                        .scrollIndicators(.hidden).scrollPosition($position).defaultScrollAnchor(.trailing)
                        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.x + $0.containerSize.width } action: { _, x in
                            end = newest - length + x / perDay
                        }
                        // The same last day, at the new width.
                        .id(window)
                        .onAppear { if let end, end < newest - 0.5 { position.scrollTo(x: max(0, (end - newest + length) * perDay - g.size.width)) } }
                    }
            }
            .frame(height: height)
            .accessibilityElement(children: .ignore).accessibilityLabel("Weight chart, \(window.title)").accessibilityValue(summary)
            .accessibilityAdjustableAction { d in
                let step = Double(window.rawValue) * (d == .increment ? 1 : -1)
                withAnimation { position.scrollTo(x: max(0, (min(right + step, newest) - newest + length - Double(window.rawValue)) / length * contentWidth)) }
            }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { contentWidth = $0 / Double(window.rawValue) * length }
        }
        .padding(.vertical, 18).padding(.horizontal, 14).card()
        .sensoryFeedback(.selection, trigger: picked)
        .onChange(of: window) { picked = nil }
        .onChange(of: log.last) { end = nil; position.scrollTo(edge: .trailing) }
    }
    @State private var contentWidth = 1.0

    private var from: Day { Day(Int((right - Double(window.rawValue)).rounded(.up))) }
    private var to: Day { min(Day(Int(right.rounded(.down))), today) }
    private var summary: String {
        guard let a = log.average(from) ?? log.average(at: Double(log.chartStart.number)), let b = log.average(at: Double(to.number)) else { return "No weight" }
        return "Average from \(Format.kilos(a)) to \(Format.kilos(b)) kg"
    }

    private var caption: some View {
        HStack {
            if let p = picked {
                Text(p.date.formatted(.dateTime.weekday().day().month())).fontWeight(.semibold)
                Spacer()
                if let w = log.weight(p) { Text(Format.kilos(w) + " kg").fontWeight(.semibold) }
                if let a = log.average(p) { Text("average \(Format.kilos(a))").foregroundStyle(.white.opacity(0.6)) }
            } else {
                Text((from.date..<to.date).formatted(.interval.day().month().year())).foregroundStyle(.white.opacity(0.6))
                Spacer()
                if let a = log.average(from), let b = log.average(to) { Text(Format.change(b - a) + " kg").fontWeight(.semibold) }
            }
        }
        .font(.subheadline).monospacedDigit().padding(.horizontal, 4).lineLimit(1)
    }

    private func draw(_ c: inout GraphicsContext, _ size: CGSize, _ perDay: Double) {
        let b = right, a = b - Double(window.rawValue), dots = window == .one || window == .three
        let bottom = size.height - 24, area = CGRect(x: 0, y: 0, width: size.width, height: bottom)
        func x(_ day: Double) -> Double { (day - a) * perDay }
        let days = Int(a.rounded(.down)) - 1...Int(b.rounded(.up)) + 1
        c.clip(to: Path(CGRect(origin: .zero, size: size)))

        // Time: a column per day, week or month.
        if window == .one {
            for d in days where Day(d).weekday >= 5 { c.fill(Path(CGRect(x: x(Double(d) - 0.5), y: 0, width: perDay, height: bottom)), with: .color(.white.opacity(0.045))) }
        }
        var lines = Path(), months = Path()
        for d in days {
            let day = Day(d), at = x(Double(d) - 0.5), number = Calendar.current.component(.day, from: day.date)
            if window == .one || (window == .three && day.weekday == 0) { lines.move(to: CGPoint(x: at, y: 0)); lines.addLine(to: CGPoint(x: at, y: bottom)) }
            if window != .one, number == 1 { months.move(to: CGPoint(x: at, y: 0)); months.addLine(to: CGPoint(x: at, y: bottom)) }
            if window == .one ? day.weekday == 0 : number == 1 {
                let name = window == .one ? day.date.formatted(.dateTime.day().month(.abbreviated)) : day.date.formatted(window == .twelve ? .dateTime.month(.narrow) : .dateTime.month(.abbreviated))
                c.draw(Text(name).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.55)), at: CGPoint(x: at + 3, y: bottom + 14), anchor: .leading)
            }
        }
        c.stroke(lines, with: .color(.white.opacity(0.06)), lineWidth: 0.5)
        c.stroke(months, with: .color(.white.opacity(0.14)), lineWidth: 1)

        guard var span = log.span(from: a, to: b, dots: dots) else {
            c.draw(Text("No weight here").font(.subheadline).foregroundStyle(.white.opacity(0.5)), at: CGPoint(x: size.width / 2, y: bottom / 2))
            return
        }
        let middle = (span.lowerBound + span.upperBound) / 2, half = max((span.upperBound - span.lowerBound) / 2, 0.4)
        span = (middle - half * 1.14)...(middle + half * 1.14)
        func y(_ kilos: Double) -> Double { bottom * (span.upperBound - kilos) / (span.upperBound - span.lowerBound) }

        // Weight: a line every 0.1 kg and a stronger one every 0.5, or wider apart when there's more to show.
        let tall = span.upperBound - span.lowerBound, major = [0.5, 1, 2, 5, 10].first { tall / $0 <= 7 } ?? 20, minor = major / 5
        for i in Int((span.lowerBound / minor).rounded(.up))...Int((span.upperBound / minor).rounded(.down)) {
            let at = y(Double(i) * minor), strong = i % 5 == 0
            c.stroke(Path { $0.move(to: CGPoint(x: 0, y: at)); $0.addLine(to: CGPoint(x: size.width, y: at)) }, with: .color(.white.opacity(strong ? 0.17 : 0.05)), lineWidth: strong ? 1 : 0.5)
        }

        // The average, in one piece between gaps.
        c.drawLayer { c in
            c.clip(to: Path(area))
            var pieces: [[CGPoint]] = [[]]
            for d in days { if d >= log.chartStart.number, let v = log.average(Day(d)) { pieces[pieces.count - 1].append(CGPoint(x: x(Double(d)), y: y(v))) } else if pieces.last?.isEmpty == false { pieces.append([]) } }
            pieces.removeAll(where: \.isEmpty)
            let level = pieces.first.map { p in p[0].x > 0 ? p[0].y : log.average(at: a).map(y) ?? p[0].y } ?? 0
            for p in pieces {
                var fill = smooth(p)
                fill.addLine(to: CGPoint(x: p.last!.x, y: level)); fill.addLine(to: CGPoint(x: p[0].x, y: level)); fill.closeSubpath()
                c.fill(fill, with: .color(.vibe.opacity(0.24)))
            }
            if window == .one {
                var stems = Path()
                for d in days { if let w = log.weight(Day(d)), let v = log.average(Day(d)) { stems.move(to: CGPoint(x: x(Double(d)), y: y(v))); stems.addLine(to: CGPoint(x: x(Double(d)), y: y(w))) } }
                c.stroke(stems, with: .color(.white.opacity(0.45)), lineWidth: 2)
            }
            for p in pieces { c.stroke(smooth(p), with: .color(.vibe), style: StrokeStyle(lineWidth: window == .one ? 5 : 3, lineCap: .round, lineJoin: .round)) }
            if dots {
                let r = window == .one ? 4.0 : 1.8
                for d in days { if let w = log.weight(Day(d)) { c.fill(Path(ellipseIn: CGRect(x: x(Double(d)) - r, y: y(w) - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(window == .one ? 1 : 0.6))) } }
            }
            if let p = picked, let v = log.average(p) {
                let at = x(Double(p.number))
                c.stroke(Path { $0.move(to: CGPoint(x: at, y: 0)); $0.addLine(to: CGPoint(x: at, y: bottom)) }, with: .color(.white.opacity(0.5)), lineWidth: 1)
                let q = CGPoint(x: at, y: y(log.weight(p) ?? v))
                c.fill(Path(ellipseIn: CGRect(x: q.x - 6, y: q.y - 6, width: 12, height: 12)), with: .color(.white))
            }
        }

        // The labels sit inside, on a bit of shade so the line can pass behind.
        for i in Int((span.lowerBound / major).rounded(.up))...max(Int((span.lowerBound / major).rounded(.up)), Int((span.upperBound / major).rounded(.down))) {
            let at = y(Double(i) * major)
            guard at > 9, at < bottom - 9 else { continue }
            let t = c.resolve(Text(Format.kilos(Double(i) * major)).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.85)))
            let s = t.measure(in: size)
            c.fill(Path(roundedRect: CGRect(x: 4, y: at - s.height / 2, width: s.width + 8, height: s.height), cornerRadius: 6), with: .color(.black.opacity(0.55)))
            c.draw(t, at: CGPoint(x: 8, y: at), anchor: .leading)
        }
    }

    /// A curve through every point.
    private func smooth(_ p: [CGPoint]) -> Path {
        Path { path in
            path.move(to: p[0])
            if p.count == 1 { path.addLine(to: p[0]) }
            for i in 0..<max(0, p.count - 1) {
                let before = p[max(0, i - 1)], after = p[min(p.count - 1, i + 2)], u = p[i], v = p[i + 1]
                path.addCurve(to: v, control1: CGPoint(x: u.x + (v.x - before.x) / 6, y: u.y + (v.y - before.y) / 6),
                              control2: CGPoint(x: v.x - (after.x - u.x) / 6, y: v.y - (after.y - u.y) / 6))
            }
        }
    }
}
