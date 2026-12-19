import Foundation
import SwiftData

@Model
final class FoodEntry {
    var id: UUID = UUID()
    var day: String = ""
    var name: String = ""
    var kcal: Double = 0
    var protein: Double?
    var carbs: Double?
    var fat: Double?
    var estimated: Bool = false
    var createdAt: Date = Date()
    /// Apple Health samples written for this entry, so they can be removed with it.
    var healthSampleIDs: [UUID] = []

    init(day: String, name: String, kcal: Double, protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil, estimated: Bool = false) {
        self.day = day
        self.name = name
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.estimated = estimated
    }
}

@Model
final class WorkoutEntry {
    var id: UUID = UUID()
    var day: String = ""
    var name: String = ""
    var minutes: Double?
    var kcal: Double?
    var fromOura: Bool = false
    var createdAt: Date = Date()

    init(day: String, name: String, minutes: Double?, kcal: Double?, fromOura: Bool) {
        self.day = day
        self.name = name
        self.minutes = minutes
        self.kcal = kcal
        self.fromOura = fromOura
    }
}

@Model
final class OuraDay {
    @Attribute(.unique) var day: String = ""
    var sleepScore: Int?
    var readiness: Int?
    var stressHighMin: Int?
    var recoveryMin: Int?
    var stressSummary: String?
    var steps: Int?
    var activeCal: Double?
    var totalCal: Double?
    var syncedAt: Date?
    var manual: Bool = false

    init(day: String) { self.day = day }
}

/// Goals and body stats. Stored as JSON in UserDefaults.
struct Profile: Codable, Equatable {
    enum Goal: String, Codable, CaseIterable, Identifiable {
        case lose, recomp, maintain, gain
        var id: String { rawValue }
        var label: String {
            switch self {
            case .lose: "Lose fat"
            case .recomp: "Recomp: lose fat, build muscle"
            case .maintain: "Maintain"
            case .gain: "Build muscle"
            }
        }
    }

    var goal: Goal = .lose
    var pace: Double = 1          // lb per week, for "lose"
    var female: Bool = true
    var age: Int?
    var heightIn: Double?
    var weightLb: Double?
    var goalWeightLb: Double?
    var workoutsPerWeek: Int = 4
    var note: String = ""
}
