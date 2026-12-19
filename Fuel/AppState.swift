import Foundation
import SwiftData
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var day: String = Day.today
    @Published var profile: Profile {
        didSet { if let d = try? JSONEncoder().encode(profile) { UserDefaults.standard.set(d, forKey: "profile") } }
    }
    @Published var health: [String: HealthBurn] = [:]
    @Published var syncing = false
    @Published var syncMessage: String?

    init() {
        if let d = UserDefaults.standard.data(forKey: "profile"), let p = try? JSONDecoder().decode(Profile.self, from: d) {
            profile = p
        } else {
            profile = Profile()
        }
    }

    var targets: Targets? { Energy.targets(profile) }

    func goTo(_ offset: Int) {
        let next = Day.add(day, offset)
        if next <= Day.today { day = next }
    }

    func refreshHealth(_ key: String) async {
        health[key] = await HealthStore.shared.burned(on: key)
    }

    func refreshHealthWeek(ending key: String) async {
        for i in 0..<7 { await refreshHealth(Day.add(key, -i)) }
    }

    /// Pulls one day from Oura and stores it, replacing that day's Oura workouts.
    func syncOura(_ key: String, context: ModelContext, quiet: Bool = false) async {
        guard OuraClient.shared.isConnected else {
            if !quiet { syncMessage = OuraError.notConnected.localizedDescription }
            return
        }
        syncing = true
        defer { syncing = false }
        do {
            let s = try await OuraClient.shared.day(key)
            let rec = ouraDay(key, context: context) ?? {
                let o = OuraDay(day: key)
                context.insert(o)
                return o
            }()
            rec.sleepScore = s.sleepScore
            rec.readiness = s.readiness
            rec.stressHighMin = s.stressHighMin
            rec.recoveryMin = s.recoveryMin
            rec.stressSummary = s.stressSummary
            rec.steps = s.steps
            rec.activeCal = s.activeCal
            rec.totalCal = s.totalCal
            rec.syncedAt = Date()
            rec.manual = false

            let old = (try? context.fetch(FetchDescriptor<WorkoutEntry>(predicate: #Predicate { $0.day == key && $0.fromOura == true }))) ?? []
            old.forEach { context.delete($0) }
            for w in s.workouts {
                context.insert(WorkoutEntry(day: key, name: w.name, minutes: w.minutes, kcal: w.kcal, fromOura: true))
            }
            try? context.save()
            syncMessage = s.missing.isEmpty ? nil : "Oura didn't return: \(s.missing.joined(separator: ", "))."
        } catch {
            var expired = false
            if case .expired? = error as? OuraError { expired = true }
            if !quiet || expired { syncMessage = error.localizedDescription }
        }
    }

    func ouraDay(_ key: String, context: ModelContext) -> OuraDay? {
        try? context.fetch(FetchDescriptor<OuraDay>(predicate: #Predicate { $0.day == key })).first
    }

    /// Fills age, height, weight and sex from Oura the first time, if goals are empty.
    func prefillFromOura() async {
        guard profile.weightLb == nil, profile.age == nil,
              let info = try? await OuraClient.shared.personalInfo() else { return }
        var p = profile
        if let a = (info["age"] as? NSNumber)?.intValue { p.age = a }
        if let kg = (info["weight"] as? NSNumber)?.doubleValue { p.weightLb = (kg * 2.2046).rounded() }
        if let m = (info["height"] as? NSNumber)?.doubleValue { p.heightIn = (m * 39.37).rounded() }
        if let sex = info["biological_sex"] as? String { p.female = sex != "male" }
        profile = p
    }
}
