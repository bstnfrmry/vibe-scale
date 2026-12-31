import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import ScaleCore

/// Draws upright, with y going down, in a picture the size of a video frame.
func picture(_ w: Int = 1080, _ h: Int = 1920, _ draw: (CGContext) -> Void) -> Gray {
    var pixels = [UInt8](repeating: 0, count: w * h)
    pixels.withUnsafeMutableBytes {
        let c = CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)
        draw(c)
    }
    return Gray(width: w, height: h, pixels: pixels)
}

/// Bars, clockwise from the top, then the middle one.
let lit = ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg"]

func scale(_ number: String, width: Double = 270, tilt: Double = 0, at p: CGPoint = CGPoint(x: 540, y: 960), paper: Double = 0.9, ink: Double = 0.35) -> Gray {
    picture { c in
        c.setFillColor(gray: 0.6, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920))
        c.translateBy(x: p.x, y: p.y); c.rotate(by: tilt); c.scaleBy(x: width / 325, y: width / 325)
        c.setFillColor(gray: 0.08, alpha: 1); c.fill(CGRect(x: -450, y: -140, width: 900, height: 900))
        c.translateBy(x: -162.5, y: -64)
        c.setFillColor(gray: paper, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 325, height: 128))
        c.setStrokeColor(gray: ink, alpha: 1); c.setLineWidth(10)
        for (i, ch) in number.enumerated() {
            guard let n = ch.wholeNumberValue else { continue }
            let x = 71 + Double(i) * 62.4, r = x + 31
            // Leaning, with gaps between the bars, like the real one.
            let ends: [Character: (Double, Double, Double, Double)] = ["a": (x + 11, 13.5, r - 3, 13.5), "b": (r + 4, 20, r, 58), "c": (r, 71, r - 4, 109), "d": (x + 3, 116, r - 11, 116),
                                                                       "e": (x, 71, x - 4, 109), "f": (x + 4, 20, x, 58), "g": (x + 7, 64.5, r - 7, 64.5)]
            for bar in lit[n] { let e = ends[bar]!; c.move(to: CGPoint(x: e.0, y: e.1)); c.addLine(to: CGPoint(x: e.2, y: e.3)) }
        }
        c.strokePath()
        c.setFillColor(gray: ink, alpha: 1); c.fill(CGRect(x: 173, y: 111, width: 7, height: 9))
    }
}

@Test func everyDigitInEveryPlace() {
    for n in 0...9 { for s in ["\(n)04", "8\(n)4", "80\(n)"] { #expect(Reader.read(scale(s))?.tenths == Int(s), "\(s)") } }
}

@Test func nearFarTiltedAndDim() {
    for width in [110.0, 135, 270, 540] { for tilt in [-0.15, 0, 0.15] {
        #expect(Reader.read(scale("793", width: width, tilt: tilt, at: CGPoint(x: 500, y: 700)))?.tenths == 793, "\(width) \(tilt)")
    } }
    #expect(Reader.read(scale("652", paper: 0.55, ink: 0.25))?.tenths == 652)
}

@Test func saysWhereItIs() throws {
    let q = try #require(Reader.read(scale("804", at: CGPoint(x: 400, y: 1200)))).quad
    #expect(abs(q.center.x - 400) < 6 && abs(q.center.y - 1200) < 6)
}

@Test func nothingToRead() {
    #expect(Reader.read(scale("")) == nil)
    #expect(Reader.read(scale("80")) == nil)      // still waking up
    #expect(Reader.read(picture { $0.setFillColor(gray: 0.9, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 1080, height: 1920)) }) == nil)
}

@Test func settles() {
    var s = Settle()
    // Climbing: never the same for long.
    for i in 0..<20 { #expect(s.add(700 + i * 5, at: Double(i) * 0.1) == nil) }
    var done: Double?
    for i in 0..<30 where done == nil { let t = 2 + Double(i) * 0.1; if s.add(i % 3 == 1 ? nil : 804, at: t) == 804 { done = t } }
    #expect(done.map { $0 >= 2.99 && $0 < 3.3 } == true)
}

@Test func settlingNeedsFramesAndStartsOver() {
    var s = Settle()
    #expect(s.add(804, at: 0) == nil)
    #expect(s.add(804, at: 1.2) == nil)           // long enough, but only two frames
    #expect(s.add(805, at: 1.3) == nil)
    #expect(s.progress < 0.3)
    var woke = Settle()
    for i in 0..<40 { #expect(woke.add(i % 2 == 0 ? 888 : 0, at: Double(i) * 0.1) == nil) }
}

@Test func phoneComesOff() {
    #expect(Weight.without(phone: 258, tenths: 804) == 80.1)
    #expect(Weight.without(phone: 0, tenths: 804) == 80.4)
}

/// The real scale. The photo is private, so it's only there on my Mac.
private let photo = URL(filePath: #filePath).appending(path: "../../../../brief/scale.jpg").standardizedFileURL
@Test(.enabled(if: FileManager.default.fileExists(atPath: photo.path))) func realPhoto() throws {
    let source = try #require(CGImageSourceCreateWithURL(photo as CFURL, nil)), image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    // The photo lies on its side, 1500 pixels across once upright. The display is at 782, 1094.
    for zoom in [1.5, 2, 4, 6] { for tilt in [-0.12, 0, 0.12] { for off in [-90.0, 0, 90] {
        let k = 1080 / 1500 * zoom
        let g = picture { c in
            c.translateBy(x: 540 + off, y: 960 - off); c.rotate(by: tilt); c.scaleBy(x: k, y: k); c.translateBy(x: -782, y: -1094)
            c.translateBy(x: 0, y: 2000); c.rotate(by: -.pi / 2)
            c.translateBy(x: 0, y: 1500); c.scaleBy(x: 1, y: -1)
            c.draw(image, in: CGRect(x: 0, y: 0, width: 2000, height: 1500))
        }
        #expect(Reader.read(g)?.tenths == 804, "zoom \(zoom) tilt \(tilt) off \(off)")
    } } }
}
@Test func quick() {
    let g = scale("804"), t = ContinuousClock().measure { for _ in 0..<10 { _ = Reader.read(g) } }
    print("One frame takes", t / 10)
}
