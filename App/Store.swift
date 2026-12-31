import ScaleCore
import SwiftUI

@MainActor final class Store: ObservableObject {
    @Published private(set) var log = Log([])
    @Published private(set) var loaded = false
    @Published private(set) var problem: String?
    @Published var weighing = false

    @AppStorage("phone") var phone = 258
    @AppStorage("remind") var remind = true
    @AppStorage("remindAt") var remindAt = 8 * 60

    private var entries: [Entry] = []
    /// Today's weights that the last one replaced, to bring back if it's undone.
    private var replaced: [Entry] = []
    private var busy = false

    var now: Date { Demo.on ? Demo.now : .now }
    var today: Day { Day(now) }
    var weighed: Bool { log.weight(today) != nil }

    /// Each time the app comes to the front.
    func opened() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        if !Demo.on { do { try await Health.allow() } catch { problem = "Couldn't ask for Apple Health. \(error.localizedDescription)" } }
        await reload()
        if !weighed { weighing = true }
        loaded = true
        await planReminders()
    }

    private func reload() async {
        if Demo.on {
            if !loaded { entries = Demo.entries }
        } else {
            do { entries = try await Health.read(); problem = Health.canSave ? nil : "Vibe Scale can't save to Apple Health. Allow it in the Health app, under Sharing." }
            catch { problem = "Couldn't read Apple Health. \(error.localizedDescription)" }
        }
        log = Log(entries)
    }

    /// Today's weight. It takes the place of the one this app saved earlier today.
    func save(_ kilos: Double, typed: Bool) async -> Bool {
        let old = entries.filter { $0.mine && Day($0.date) == today }
        guard await change({ try await Health.save(kilos, at: self.now, typed: typed); try await Health.delete(old.map(\.id)) },
                           demo: { $0.removeAll(where: old.contains); $0.append(Entry(date: self.now, kilos: kilos)) }) else { return false }
        replaced = old
        await planReminders()
        return true
    }
    /// Takes back the weight just saved.
    func undo() async -> Bool {
        guard let last = entries.last(where: { $0.mine && Day($0.date) == today }) else { return false }
        let back = replaced
        guard await change({ for e in back { try await Health.save(e.kilos, at: e.date, typed: false) }; try await Health.delete([last.id]) },
                           demo: { $0.removeAll { $0 == last }; $0 += back }) else { return false }
        replaced = []
        await planReminders()
        return true
    }
    func correct(_ e: Entry, to kilos: Double) async -> Bool {
        await change({ try await Health.save(kilos, at: e.date, typed: true); try await Health.delete([e.id]) },
                     demo: { $0.removeAll { $0 == e }; $0.append(Entry(date: e.date, kilos: kilos)) })
    }
    func delete(_ e: Entry) async -> Bool {
        let done = await change({ try await Health.delete([e.id]) }, demo: { $0.removeAll { $0 == e } })
        await planReminders()
        return done
    }

    private func change(_ real: () async throws -> Void, demo: (inout [Entry]) -> Void) async -> Bool {
        if Demo.on { demo(&entries); entries.sort { $0.date < $1.date }; log = Log(entries); return true }
        do { try await real() } catch {
            await reload()
            problem = "Not saved to Apple Health. \(error.localizedDescription)"
            return false
        }
        await reload()
        return true
    }

    func planReminders() async { if !Demo.on { await Reminders.plan(on: remind, minutes: remindAt, weighed: weighed) } }
}
