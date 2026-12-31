import Foundation

/// Waits for the number to stop moving.
public struct Settle {
    public static let seconds = 1.0, frames = 5
    private var tenths: Int?, since = 0.0, last = 0.0, count = 0
    public init() {}

    /// From 0 to 1. At 1, the number has held long enough.
    public private(set) var progress = 0.0

    /// Give it every frame, also those that couldn't be read. Returns the number once it has settled.
    public mutating func add(_ read: Int?, at time: Double) -> Int? {
        // Every bar on is the scale waking up.
        guard let read, read > 0, read != 888 else {
            // One unreadable frame says nothing. A long gap does: you may have stepped off.
            if tenths != nil, time - last > 1.5 { self = Settle() }
            return nil
        }
        if read != tenths || time - last > 1.5 { tenths = read; since = time; count = 0 }
        last = time; count += 1
        progress = min(1, (time - since) / Self.seconds, Double(count) / Double(Self.frames))
        return progress >= 1 ? read : nil
    }
}

public enum Weight {
    /// What you weigh, to the 0.1 kg the scale shows.
    public static func without(phone grams: Int, tenths: Int) -> Double { ((Double(tenths) * 100 - Double(grams)) / 100).rounded() / 10 }
}
