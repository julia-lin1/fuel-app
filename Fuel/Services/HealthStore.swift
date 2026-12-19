import Foundation
import HealthKit

/// Reads calories burned from Apple Health and writes logged food to it.
final class HealthStore {
    static let shared = HealthStore()
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let active = HKQuantityType(.activeEnergyBurned)
    private let basal = HKQuantityType(.basalEnergyBurned)
    private let dietEnergy = HKQuantityType(.dietaryEnergyConsumed)
    private let dietProtein = HKQuantityType(.dietaryProtein)
    private let dietCarbs = HKQuantityType(.dietaryCarbohydrates)
    private let dietFat = HKQuantityType(.dietaryFatTotal)

    func requestAccess() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(
            toShare: [dietEnergy, dietProtein, dietCarbs, dietFat],
            read: [active, basal]
        )
    }

    func burned(on day: String) async -> HealthBurn? {
        guard isAvailable else { return nil }
        let start = Day.date(day)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return nil }
        async let a = sum(active, start, end)
        async let b = sum(basal, start, end)
        let (av, bv) = await (a, b)
        if av == nil && bv == nil { return nil }
        return HealthBurn(active: av ?? 0, basal: bv ?? 0)
    }

    private func sum(_ type: HKQuantityType, _ start: Date, _ end: Date) async -> Double? {
        let pred = HKSamplePredicate.quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end))
        let q = HKStatisticsQueryDescriptor(predicate: pred, options: .cumulativeSum)
        do {
            return try await q.result(for: store)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        } catch {
            return nil
        }
    }

    /// Saves one food entry as Health samples. Returns their IDs so they can be deleted later.
    func save(food: FoodEntry) async -> [UUID] {
        guard isAvailable else { return [] }
        let when = food.day == Day.today ? food.createdAt : Day.date(food.day).addingTimeInterval(12 * 3600)
        let meta: [String: Any] = [HKMetadataKeyFoodType: food.name]
        var samples: [HKQuantitySample] = [
            HKQuantitySample(type: dietEnergy, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: food.kcal), start: when, end: when, metadata: meta)
        ]
        let grams: [(HKQuantityType, Double?)] = [(dietProtein, food.protein), (dietCarbs, food.carbs), (dietFat, food.fat)]
        for (t, v) in grams {
            if let v, v > 0 {
                samples.append(HKQuantitySample(type: t, quantity: HKQuantity(unit: .gram(), doubleValue: v), start: when, end: when, metadata: meta))
            }
        }
        do {
            try await store.save(samples)
            return samples.map(\.uuid)
        } catch {
            return []
        }
    }

    func delete(sampleIDs: [UUID]) async {
        guard isAvailable, !sampleIDs.isEmpty else { return }
        let pred = HKQuery.predicateForObjects(with: Set(sampleIDs))
        for t in [dietEnergy, dietProtein, dietCarbs, dietFat] {
            _ = try? await store.deleteObjects(of: t, predicate: pred)
        }
    }
}
