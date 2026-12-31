import ScaleCore
import SwiftUI

struct MainView: View {
    @EnvironmentObject private var store: Store
    @State private var settings = false
    @State private var editing: Entry?
    @State private var top = 60.0

    var body: some View {
        ZStack {
            Aurora()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if let p = store.problem { Label(p, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Color.vibe) }
                    if store.log.rows.isEmpty {
                        ContentUnavailableView("No weight yet", systemImage: "scalemass", description: Text("Weigh yourself, or allow Vibe Scale to read your weight in the Health app.")).padding(.top, 60)
                    } else {
                        ChartView(log: store.log, today: store.today)
                        table
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            // Fades out under the clock.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .init(x: 0.5, y: 0.55), endPoint: .bottom).frame(height: top)
                    Color.black
                }.ignoresSafeArea()
            }
            GeometryReader { g in Color.clear.onChange(of: g.safeAreaInsets.top, initial: true) { top = $1 } }.allowsHitTesting(false)
        }
        .sheet(isPresented: $settings) { SettingsView().environmentObject(store).fontDesign(.rounded) }
        .sheet(item: $editing) { e in
            TypeView(title: Day(e.date).date.formatted(.dateTime.weekday(.wide).day().month()), start: e.kilos) { await store.correct(e, to: $0) } delete: { await store.delete(e) }
                .environmentObject(store)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                if let r = store.log.rows.first {
                    Text(r.day == store.today ? "Today" : r.day.date.formatted(.dateTime.weekday(.wide).day().month())).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.6))
                    BigWeight(kilos: r.entry.kilos)
                    HStack(spacing: 0) {
                        Text("Average \(Format.kilos(r.average))")
                        if let v = r.rhythm { Text("  ·  "); Text("\(Format.change(v)) kg a week").foregroundStyle(Color.vibe) }
                    }.font(.subheadline.weight(.semibold)).monospacedDigit()
                } else { Text("Vibe Scale").font(.system(size: 42, weight: .bold, design: .rounded)) }
            }
            Spacer()
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    RoundButton("camera", store.weighed ? "Weigh again" : "Weigh yourself") { store.weighing = true }
                    RoundButton("gearshape", "Settings") { settings = true }
                }
            }
        }
        .padding(.top, 8)
    }

    private var table: some View {
        LazyVStack(spacing: 0) {
            Columns { Text("Date") } weight: { Text("Weight") } average: { Text("Average") } rhythm: { Text("kg/week") }
                .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.5)).padding(.bottom, 6).accessibilityHidden(true)
            ForEach(store.log.rows) { r in
                Button { editing = r.entry } label: { row(r) }.buttonStyle(.plain).disabled(!r.entry.mine)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(r.day.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .accessibilityValue("\(Format.kilos(r.entry.kilos)) kg, average \(Format.kilos(r.average))" + (r.rhythm.map { ", \(Format.change($0)) a week" } ?? ""))
                    .accessibilityAddTraits(r.entry.mine ? .isButton : [])
            }
        }
        .padding(.horizontal, 6)
    }
    private func row(_ r: Log.Row) -> some View {
        let year = Calendar.current.component(.year, from: r.day.date) != Calendar.current.component(.year, from: store.now)
        return Columns {
            Text(r.day.date.formatted(year ? .dateTime.day().month().year() : .dateTime.weekday().day().month())).foregroundStyle(.white.opacity(0.6))
        } weight: { Text(Format.kilos(r.entry.kilos)).fontWeight(.semibold) } average: { Text(Format.kilos(r.average)).foregroundStyle(.white.opacity(0.75)) } rhythm: {
            Text(r.rhythm.map(Format.change) ?? "").fontWeight(.semibold).foregroundStyle(Color.vibe)
        }
        .font(.subheadline).monospacedDigit().lineLimit(1).padding(.vertical, 11).contentShape(.rect)
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.06)).frame(height: 0.5) }
    }
}

private struct Columns<D: View, W: View, A: View, R: View>: View {
    @ViewBuilder let date: D
    @ViewBuilder let weight: W
    @ViewBuilder let average: A
    @ViewBuilder let rhythm: R
    var body: some View {
        HStack(spacing: 8) {
            date.frame(maxWidth: .infinity, alignment: .leading)
            weight.frame(width: 62, alignment: .trailing)
            average.frame(width: 66, alignment: .trailing)
            rhythm.frame(width: 66, alignment: .trailing)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var refused = false

    private var time: Binding<Date> {
        Binding { store.today.time(minutes: store.remindAt) } set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); store.remindAt = c.hour! * 60 + c.minute! }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Phone, case and wallet") {
                        HStack(spacing: 4) {
                            TextField("0", value: Binding { store.phone } set: { store.phone = min(max($0, 0), 2000) }, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 70)
                                .accessibilityLabel("Weight of the phone in grams")
                            Text("g")
                        }
                    }
                } footer: { Text("Taken off what the scale shows, but not off a weight you type.") }
                Section {
                    Toggle("Remind me", isOn: $store.remind)
                    if store.remind { DatePicker("At", selection: time, displayedComponents: .hourAndMinute) }
                    if store.remind, refused { Button("Allow notifications in Settings") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) } }
                } footer: { Text("Only on days you haven't weighed yourself yet.") }
                Section { Button("Open the Health app") { openURL(URL(string: "x-apple-health://")!) } } footer: { Text("Your weights are kept in Apple Health.") }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .task(id: "\(store.remind)\(store.remindAt)") { await store.planReminders(); refused = await Reminders.refused() }
    }
}
