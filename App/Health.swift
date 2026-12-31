import Foundation
import HealthKit
import ScaleCore

/// Apple Health is where the weights live. The app keeps no copy.
enum Health {
    static let store = HKHealthStore(), mass = HKQuantityType(.bodyMass), kilo = HKUnit.gramUnit(with: .kilo)
    static var canSave: Bool { store.authorizationStatus(for: mass) == .sharingAuthorized }

    static func allow() async throws {
        // Asking again while the sheet is closing can hang, so only when there's something to ask.
        if try await store.statusForAuthorizationRequest(toShare: [mass], read: [mass]) != .unnecessary { try await store.requestAuthorization(toShare: [mass], read: [mass]) }
    }
    static func read() async throws -> [Entry] {
        let me = HKSource.default()
        return try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: mass)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store).map {
            let source = $0.sourceRevision.source
            return Entry(id: $0.uuid, date: $0.startDate, kilos: $0.quantity.doubleValue(for: kilo), source: source.name, mine: source == me)
        }
    }
    static func save(_ kilos: Double, at date: Date, typed: Bool) async throws {
        try await store.save(HKQuantitySample(type: mass, quantity: HKQuantity(unit: kilo, doubleValue: kilos), start: date, end: date, metadata: [HKMetadataKeyWasUserEntered: typed]))
    }
    static func delete(_ ids: [UUID]) async throws {
        guard !ids.isEmpty else { return }
        let these = NSCompoundPredicate(andPredicateWithSubpredicates: [HKQuery.predicateForObjects(with: Set(ids)), HKQuery.predicateForObjects(from: .default())])
        _ = try await store.deleteObjects(of: mass, predicate: these)
    }
}
