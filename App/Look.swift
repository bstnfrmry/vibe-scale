import SwiftUI

/// The look of the Vibe apps: black, one red, and a slow glow at the top.
extension Color {
    static let vibe = Color(red: 1, green: 0.16, blue: 0.27)
    static let vibeDeep = Color(red: 0.68, green: 0.03, blue: 0.13)
}

struct Aurora: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: still || phase != .active)) { c in
            let t = still ? 0 : c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            let a = Float(sin(t * 0.31)) * 0.16, b = Float(cos(t * 0.23)) * 0.13, g = Float(sin(t * 0.17)) * 0.1
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5 + a, 0], [1, 0], [0, 0.42 + b], [0.5 + b, 0.36 + a], [1, 0.5 + g], [0, 1], [0.5, 1], [1, 1],
            ], colors: [
                .vibeDeep.opacity(0.75), .vibe.opacity(0.5), .vibeDeep.opacity(0.35),
                .vibeDeep.opacity(0.22), .vibeDeep.opacity(0.42), .vibe.opacity(0.2),
                .black, .black, .black,
            ])
        }
        .opacity(0.45)
        .frame(height: 400)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.black)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 28))
            .overlay {
                RoundedRectangle(cornerRadius: 28).strokeBorder(
                    LinearGradient(colors: [.vibe.opacity(0.7), .white.opacity(0.08), .vibe.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
    }
}
extension View { func card() -> some View { modifier(Card()) } }

struct RoundButton: View {
    let icon: String, label: String, action: () -> Void
    init(_ icon: String, _ label: String, action: @escaping () -> Void) { self.icon = icon; self.label = label; self.action = action }
    var body: some View {
        // Without a shape, only the lines of the icon take a tap when the camera is behind.
        Button(action: action) { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle) }
            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(label)
    }
}

/// The big number, white running into red.
struct BigWeight: View {
    let kilos: Double
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Format.kilos(kilos)).font(.system(size: 64, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                .foregroundStyle(LinearGradient(stops: [.init(color: .white, location: 0.35), .init(color: .vibe, location: 0.95)], startPoint: .top, endPoint: .bottom))
            Text("kg").font(.title2.weight(.semibold)).foregroundStyle(.white.opacity(0.6))
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(Format.kilos(kilos)) kg").accessibilityAddTraits(.isStaticText)
    }
}

enum Format {
    static func kilos(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1)).grouping(.never)) }
    /// With its sign, and none for a change too small to see.
    static func change(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        return r == 0 ? kilos(0) : (r > 0 ? "+" : "−") + kilos(abs(r))
    }
}
