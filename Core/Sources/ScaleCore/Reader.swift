import CoreGraphics
import Foundation

/// A picture in shades of grey, 0 for black.
public struct Gray: Sendable {
    public let width, height: Int
    public var pixels: [UInt8]
    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(width > 1 && height > 1 && pixels.count == width * height)
        self.width = width; self.height = height; self.pixels = pixels
    }

    /// The shade between pixels. Outside, the closest edge.
    func at(_ p: CGPoint) -> Double {
        let x0 = Int(min(max(p.x, 0), Double(width - 2))), y0 = Int(min(max(p.y, 0), Double(height - 2)))
        let fx = min(max(p.x - Double(x0), 0), 1), fy = min(max(p.y - Double(y0), 0), 1), i = y0 * width + x0
        let top = Double(pixels[i]) * (1 - fx) + Double(pixels[i + 1]) * fx
        let bottom = Double(pixels[i + width]) * (1 - fx) + Double(pixels[i + width + 1]) * fx
        return top * (1 - fy) + bottom * fy
    }

    /// Averages squares of n by n pixels.
    func smaller(by n: Int) -> Gray {
        guard n > 1 else { return self }
        let w = width / n, h = height / n
        var out = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeBufferPointer { p in
            for y in 0..<h { for x in 0..<w {
                var sum = 0
                for j in 0..<n { let row = (y * n + j) * width + x * n; for i in 0..<n { sum += Int(p[row + i]) } }
                out[y * w + x] = UInt8(sum / (n * n))
            } }
        }
        return Gray(width: w, height: h, pixels: out)
    }
}

/// The corners of the display in the picture.
public struct Quad: Equatable, Sendable {
    public var topLeft, topRight, bottomRight, bottomLeft: CGPoint
    public var corners: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }
    public var center: CGPoint { point(0.5, 0.5) }

    /// From 0 to 1 across and down the display, to a place in the picture.
    func point(_ u: Double, _ v: Double) -> CGPoint {
        func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: a.x * (1 - t) + b.x * t, y: a.y * (1 - t) + b.y * t) }
        return mix(mix(topLeft, topRight, u), mix(bottomLeft, bottomRight, u), v)
    }
    func scaled(_ s: Double) -> Quad {
        func up(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x + 0.5) * s - 0.5, y: (p.y + 0.5) * s - 0.5) }
        return Quad(topLeft: up(topLeft), topRight: up(topRight), bottomRight: up(bottomRight), bottomLeft: up(bottomLeft))
    }
}

public struct Reading: Equatable, Sendable {
    /// Tenths of a kilo, so 804 is 80.4 kg.
    public let tenths: Int
    public let quad: Quad
    /// How clearly the bars were on or off, from 0 to 0.5.
    public let clarity: Double
    public var kilos: Double { Double(tenths) / 10 }
}

/// Reads a scale with three seven-segment digits, dark on a bright display set in black glass.
public enum Reader {
    public static func read(_ picture: Gray) -> Reading? {
        // Small enough to be quick. The digits are then read at full size.
        let n = max(1, Int((Double(min(picture.width, picture.height)) / 540).rounded()))
        var best: Reading?
        for found in displays(in: picture.smaller(by: n)) {
            let quad = found.scaled(Double(n))
            if let (tenths, clarity) = digits(in: picture, quad), clarity > best?.clarity ?? 0 { best = Reading(tenths: tenths, quad: quad, clarity: clarity) }
        }
        return best
    }

    // MARK: Finding the display

    /// Bright shapes, about 2.5 times wider than high, with something dark above and below.
    static func displays(in g: Gray) -> [Quad] {
        let w = g.width, h = g.height
        var out: [Quad] = [], stack: [Int] = []
        for level in stride(from: 100, through: 220, by: 20) {
            var todo = g.pixels.map { Int($0) >= level }
            for start in 0..<w * h where todo[start] {
                todo[start] = false; stack.append(start)
                var count = 0, edge = false
                var tl = (Int.max, 0), br = (Int.min, 0), bl = (Int.max, 0), tr = (Int.min, 0)
                while let i = stack.popLast() {
                    count += 1
                    let x = i % w, y = i / w
                    if x + y < tl.0 { tl = (x + y, i) }
                    if x + y > br.0 { br = (x + y, i) }
                    if x - y < bl.0 { bl = (x - y, i) }
                    if x - y > tr.0 { tr = (x - y, i) }
                    if x == 0 || y == 0 || x == w - 1 || y == h - 1 { edge = true }
                    if x > 0, todo[i - 1] { todo[i - 1] = false; stack.append(i - 1) }
                    if x < w - 1, todo[i + 1] { todo[i + 1] = false; stack.append(i + 1) }
                    if y > 0, todo[i - w] { todo[i - w] = false; stack.append(i - w) }
                    if y < h - 1, todo[i + w] { todo[i + w] = false; stack.append(i + w) }
                }
                guard !edge, count > 250 else { continue }
                func p(_ i: Int) -> CGPoint { CGPoint(x: i % w, y: i / w) }
                let q = Quad(topLeft: p(tl.1), topRight: p(tr.1), bottomRight: p(br.1), bottomLeft: p(bl.1))
                if looksRight(q, count: count, level: Double(level), in: g) { out.append(q) }
            }
        }
        return out
    }

    private static func looksRight(_ q: Quad, count: Int, level: Double, in g: Gray) -> Bool {
        func length(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
        let top = length(q.topLeft, q.topRight), bottom = length(q.bottomLeft, q.bottomRight)
        let left = length(q.topLeft, q.bottomLeft), right = length(q.topRight, q.bottomRight)
        let wide = (top + bottom) / 2, high = (left + right) / 2
        guard wide >= 30, high >= 11, (1.9...3.4).contains(wide / high), abs(top - bottom) < wide * 0.15, abs(left - right) < high * 0.3,
              Double(count) > wide * high * 0.5 else { return false }
        var sum = 0.0, seen = 0.0
        for u in stride(from: 0.1, through: 0.9, by: 0.1) {
            for v in [-0.18, 1.18] {
                let p = q.point(u, v)
                guard p.x >= 0, p.y >= 0, p.x < Double(g.width), p.y < Double(g.height) else { continue }
                sum += g.at(p); seen += 1
            }
        }
        return seen >= 9 && sum / seen < level * 0.75
    }

    // MARK: Reading the digits

    /// Where the digits are, as parts of the display's width and height. Measured on a Terraillon.
    enum Layout {
        static let left = 0.219, pitch = 0.192, width = 0.095, top = 0.105, height = 0.8, slant = 0.026
    }
    /// The seven bars: across and down their digit, and whether they lie flat.
    static let bars: [(u: Double, v: Double, flat: Bool)] =
        [(0.5, 0, true), (0, 0.25, false), (1, 0.25, false), (0.5, 0.5, true), (0, 0.75, false), (1, 0.75, false), (0.5, 1, true)]
    /// Which bars are on, as a string in the order above. Some displays draw 7 with an extra bar.
    static let shapes: [[Bool]: Int] = {
        let all = ["1110111": 0, "0010010": 1, "1011101": 2, "1011011": 3, "0111010": 4, "1101011": 5, "1101111": 6, "1010010": 7, "1110010": 7, "1111111": 8, "1111011": 9]
        return Dictionary(uniqueKeysWithValues: all.map { ($0.key.map { $0 == "1" }, $0.value) })
    }()

    static func digits(in g: Gray, _ quad: Quad) -> (Int, Double)? {
        // Most of the display is background.
        var shades: [Double] = []
        for v in stride(from: 0.06, through: 0.94, by: 0.08) { for u in stride(from: 0.03, through: 0.97, by: 0.02) { shades.append(g.at(quad.point(u, v))) } }
        shades.sort()
        let paper = shades[Int(Double(shades.count) * 0.7)]
        var best: (Int, Double)?
        // The corners are never exact, so it tries a little to each side.
        for dx in stride(from: -0.03, through: 0.031, by: 0.01) {
            for dy in stride(from: -0.04, through: 0.041, by: 0.02) {
                if let r = digits(in: g, quad, paper: paper, dx, dy), r.1 > best?.1 ?? 0.08 { best = r }
            }
        }
        return best
    }

    private static func digits(in g: Gray, _ quad: Quad, paper: Double, _ dx: Double, _ dy: Double) -> (Int, Double)? {
        var number = 0, clarity = 0.5
        for d in 0..<3 {
            let shade = bars.map { bar in
                var sum = 0.0
                for along in [-0.16, -0.08, 0, 0.08, 0.16] {
                    for across in [-0.01, 0, 0.01] {
                        let u = bar.flat ? bar.u + along * 1.2 : bar.u, v = bar.flat ? bar.v : bar.v + along * 0.7
                        sum += g.at(quad.point(Layout.left + dx + Layout.pitch * Double(d) + Layout.width * u + Layout.slant * (0.5 - v) + (bar.flat ? 0 : across),
                                               Layout.top + dy + Layout.height * v + (bar.flat ? across * 2 : 0)))
                    }
                }
                return sum / 15
            }
            let ink = shade.min()!
            guard paper - ink > 30 else { return nil }
            let middle = (paper + ink) / 2
            guard let n = shapes[shade.map { $0 < middle }] else { return nil }
            number = number * 10 + n
            clarity = min(clarity, shade.map { abs($0 - middle) }.min()! / (paper - ink))
        }
        return (number, clarity)
    }
}
