import ScaleCore
import SwiftUI

/// Made-up weights and a drawn scale, for the tests and the pictures. Only in the simulator.
enum Demo {
#if targetEnvironment(simulator)
    static let on = ProcessInfo.processInfo.environment["DEMO"] != nil
#else
    static let on = false
#endif
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 30, hour: 9, minute: 41))!
    /// What the drawn scale shows, in tenths of a kilo.
    static let shows = 724

    static var entries: [Entry] {
        (1...400).compactMap { back in
            // A few days off, as in real life.
            guard back % 9 != 4, back % 23 != 7 else { return nil }
            let b = Double(back), noise = sin(b * 1.7) * 0.35 + sin(b * 4.1) * 0.3
            let kilos = 72.3 + b * 0.011 + sin(b / 38) * 0.9 + sin(b / 9) * 0.15 + noise
            return Entry(date: Day(now).adding(-back).time(minutes: 500 + back % 40), kilos: (kilos * 10).rounded() / 10, source: back > 200 ? "Another app" : "Vibe Scale", mine: back <= 200)
        }.reversed()
    }

    /// The scale from above, as the camera would see it.
    @MainActor static func picture(_ tenths: Int) -> UIImage {
        let size = CGSize(width: 1080, height: 1920), format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { r in
            let c = r.cgContext
            UIColor(red: 0.42, green: 0.36, blue: 0.3, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.5, green: 0.44, blue: 0.37, alpha: 1).setStroke(); c.setLineWidth(7)
            for i in 0...8 { let p = Double(i) * 250 - 60; c.move(to: CGPoint(x: p, y: 0)); c.addLine(to: CGPoint(x: p, y: 1920)); c.move(to: CGPoint(x: 0, y: p)); c.addLine(to: CGPoint(x: 1080, y: p)) }
            c.strokePath()
            c.translateBy(x: 540, y: 760); c.rotate(by: 0.035); c.scaleBy(x: 1.05, y: 1.05)
            UIColor(white: 0.07, alpha: 1).setFill(); UIBezierPath(roundedRect: CGRect(x: -470, y: -150, width: 940, height: 940), cornerRadius: 30).fill()
            c.translateBy(x: -162.5, y: -64)
            UIColor(red: 0.84, green: 0.91, blue: 0.95, alpha: 1).setFill(); UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 325, height: 128), cornerRadius: 5).fill()
            UIColor(red: 0.2, green: 0.23, blue: 0.29, alpha: 1).set(); c.setLineWidth(11)
            let lit = ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg"]
            for (i, ch) in String(format: "%03d", tenths).enumerated() {
                let x = 71 + Double(i) * 62.4, r = x + 31
                let ends: [Character: (Double, Double, Double, Double)] = ["a": (x + 5, 13.5, r + 3, 13.5), "b": (r + 4, 20, r, 58), "c": (r, 71, r - 4, 109), "d": (x - 3, 116, r - 5, 116),
                                                                           "e": (x, 71, x - 4, 109), "f": (x + 4, 20, x, 58), "g": (x + 4, 64.5, r - 4, 64.5)]
                for bar in lit[ch.wholeNumberValue!] { let e = ends[bar]!; c.move(to: CGPoint(x: e.0, y: e.1)); c.addLine(to: CGPoint(x: e.2, y: e.3)) }
            }
            c.strokePath(); c.fill(CGRect(x: 173, y: 111, width: 8, height: 9))
            ("kg" as NSString).draw(at: CGPoint(x: 286, y: 94), withAttributes: [.font: UIFont.systemFont(ofSize: 22, weight: .medium), .foregroundColor: UIColor(red: 0.2, green: 0.23, blue: 0.29, alpha: 1)])
        }
    }
    static func gray(_ image: UIImage) -> Gray {
        let w = 1080, h = 1920
        var pixels = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
                .draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return Gray(width: w, height: h, pixels: pixels)
    }
}
