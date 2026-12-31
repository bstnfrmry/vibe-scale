import AVFoundation
import ScaleCore
import SwiftUI

/// Point it at the scale. It saves by itself, then goes to the main screen.
struct CameraView: View {
    @EnvironmentObject private var store: Store
    @StateObject private var camera = Camera()
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @AppStorage("zoom") private var zoom = 4.0
    @State private var pinchedFrom: Double?
    @State private var typing = false
    @State private var outcome = Outcome.none
    enum Outcome: Equatable { case none, saving, saved, odd, failed }

    var body: some View {
        reading
            .sheet(isPresented: $typing) {
                TypeView(title: "Today's weight", start: nil) { kilos in
                    guard await store.save(kilos, typed: true) else { return false }
                    store.weighing = false
                    return true
                }.environmentObject(store)
            }
    }

    private var reading: some View {
        screen
        .onChange(of: phase, initial: true) {
            if phase == .active { Task { await camera.start(zoom: zoom) } }
            if phase == .background { camera.stop() }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; camera.stop() }
        // Nothing is saved behind the keyboard.
        .onChange(of: typing) { camera.hold(typing) }
        .onChange(of: camera.settled) { settled() }
        .task(id: outcome) { await moveOn() }
        .sensoryFeedback(.success, trigger: outcome) { (_: Outcome, now: Outcome) -> Bool in now == .saved }
        .sensoryFeedback(.warning, trigger: outcome) { (_: Outcome, now: Outcome) -> Bool in now == .odd || now == .failed }
        .animation(.snappy, value: camera.settled).animation(.snappy, value: outcome)
    }

    private var screen: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if camera.access == .no { noAccess } else {
                picture.ignoresSafeArea().accessibilityHidden(true)
                outline
                VStack { Spacer(); if let t = camera.settled { result(t) } else { live } }.padding(18)
            }
        }
        .overlay(alignment: .top) {
            HStack {
                RoundButton("xmark", "Skip") { store.weighing = false }
                Spacer()
                RoundButton("keyboard", "Type the weight") { typing = true }
            }.padding(.horizontal, 18).padding(.top, 8)
        }
    }

    private func pinched(_ by: Double, ended: Bool) {
        let from = pinchedFrom ?? zoom
        pinchedFrom = ended ? nil : from
        zoom = min(max(from * by, Camera.zooms.lowerBound), Camera.zooms.upperBound)
        camera.zoom(zoom)
    }

    @ViewBuilder private var picture: some View {
        if let d = camera.drawing {
            GeometryReader { g in Image(uiImage: d).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
        } else { Preview(session: camera.session, pinched: { pinched($0, ended: $1) }) }
    }

    private func weight(_ tenths: Int) -> Double { Weight.without(phone: store.phone, tenths: tenths) }
    private func save(_ kilos: Double) {
        outcome = .saving
        Task { outcome = await store.save(kilos, typed: false) ? .saved : .failed }
    }
    private func settled() {
        guard let tenths = camera.settled else { return }
        let kilos = weight(tenths)
        if store.log.isOdd(kilos, on: store.today) { outcome = .odd } else { save(kilos) }
    }
    /// Long enough to read it, and to undo.
    private func moveOn() async {
        guard outcome == .saved, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
        store.weighing = false
    }
    private func again() { outcome = .none; camera.again() }

    private var outline: some View {
        GeometryReader { g in
            if let r = camera.reading {
                // The preview fills the screen, so it's cut on the sides.
                let s = max(g.size.width / camera.size.width, g.size.height / camera.size.height)
                let dx = (g.size.width - camera.size.width * s) / 2, dy = (g.size.height - camera.size.height * s) / 2
                Path { p in p.addLines(r.quad.corners.map { CGPoint(x: $0.x * s + dx, y: $0.y * s + dy) }); p.closeSubpath() }
                    .stroke(Color.vibe, style: StrokeStyle(lineWidth: 4, lineJoin: .round)).shadow(color: .vibe, radius: 10)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    private var live: some View {
        VStack(spacing: 12) {
            if let r = camera.reading { BigWeight(kilos: weight(r.tenths)).opacity(0.6 + camera.progress * 0.4) } else { Text("Point at the number").font(.title3.weight(.semibold)).padding(.vertical, 8) }
            ProgressView(value: camera.progress).tint(.vibe)
        }.panel()
    }

    private func result(_ tenths: Int) -> some View {
        VStack(spacing: 14) {
            BigWeight(kilos: weight(tenths))
            switch outcome {
            case .odd:
                Text("That's far from your average. Is it right?").font(.headline).multilineTextAlignment(.center)
                HStack(spacing: 10) { wide("Again", action: again).buttonStyle(.glass); wide("Save") { save(weight(tenths)) }.buttonStyle(.glassProminent) }
            case .failed:
                Text(store.problem ?? "Not saved.").font(.subheadline).multilineTextAlignment(.center)
                HStack(spacing: 10) { wide("Skip") { store.weighing = false }.buttonStyle(.glass); wide("Try again") { save(weight(tenths)) }.buttonStyle(.glassProminent) }
            case .saved:
                HStack(spacing: 10) {
                    wide("Undo") { outcome = .saving; Task { if await store.undo() { again() } else { outcome = .failed } } }.buttonStyle(.glass)
                    wide("Done") { store.weighing = false }.buttonStyle(.glassProminent)
                }
            case .none, .saving: ProgressView().frame(height: 44)
            }
        }.panel()
    }
    private func wide(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
    }

    private var noAccess: some View {
        ContentUnavailableView {
            Label("No camera", systemImage: "camera")
        } description: { Text("Vibe Scale needs the camera to read your scale. You can also type your weight.") } actions: {
            Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
        }
    }
}

private extension View {
    func panel() -> some View { frame(maxWidth: .infinity).padding(20).glassEffect(.regular.tint(.black.opacity(0.45)), in: .rect(cornerRadius: 28)) }
}

/// A weight typed by hand: today's, or a correction.
struct TypeView: View {
    let title: String, start: Double?
    let save: (Double) async -> Bool
    var delete: (() async -> Bool)?
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var failed = false
    @State private var saving = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField(store.log.rows.first.map { Format.kilos($0.entry.kilos) } ?? "70", text: $text).keyboardType(.decimalPad).focused($focused)
                        .font(.system(size: 64, weight: .bold, design: .rounded)).multilineTextAlignment(.trailing).accessibilityLabel("Weight")
                    Text("kg").font(.title2.weight(.semibold)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, alignment: .leading)
                }
                if failed { Text(store.problem ?? "Not saved.").font(.footnote).foregroundStyle(Color.vibe).multilineTextAlignment(.center) }
                if let delete { Button("Delete this weight", role: .destructive) { run(delete) }.disabled(saving) }
                Spacer(minLength: 0)
            }
            .padding(24)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { if let k = Typed.kilos(text) { run { await save(k) } } }.disabled(Typed.kilos(text) == nil || saving) }
            }
        }
        .presentationDetents([.medium]).fontDesign(.rounded)
        .onAppear { text = start.map(Format.kilos) ?? ""; focused = true }
    }
    private func run(_ action: @escaping () async -> Bool) {
        saving = true
        Task { if await action() { dismiss() } else { failed = true }; saving = false }
    }
}

private struct Preview: UIViewRepresentable {
    final class Screen: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }
    /// Pinches are caught here, by the view under the buttons.
    final class Pincher: NSObject {
        var pinched: (Double, Bool) -> Void = { _, _ in }
        @objc func pinch(_ g: UIPinchGestureRecognizer) { if g.state != .possible { pinched(g.scale, g.state != .began && g.state != .changed) } }
    }
    let session: AVCaptureSession, pinched: (Double, Bool) -> Void
    func makeCoordinator() -> Pincher { Pincher() }
    func makeUIView(context: Context) -> Screen {
        let v = Screen(), l = v.layer as! AVCaptureVideoPreviewLayer
        l.session = session; l.videoGravity = .resizeAspectFill
        v.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Pincher.pinch)))
        return v
    }
    func updateUIView(_ v: Screen, context: Context) { context.coordinator.pinched = pinched }
}
