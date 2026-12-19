import Foundation

struct Targets {
    let bmr: Double
    let maintenance: Double
    let calories: Double
    let protein: Double
    let weeksToGoal: Int?
}

struct HealthBurn: Equatable {
    var active: Double
    var basal: Double
}

struct Burn {
    let kcal: Double?
    let source: String
}

enum Energy {
    static let calorieFloor: Double = 1200

    /// Mifflin-St Jeor resting energy, kcal/day.
    static func bmr(_ p: Profile) -> Double? {
        guard let w = p.weightLb, let h = p.heightIn, let a = p.age else { return nil }
        let kg = w * 0.4536, cm = h * 2.54
        return 10 * kg + 6.25 * cm - 5 * Double(a) + (p.female ? -161 : 5)
    }

    static func targets(_ p: Profile) -> Targets? {
        guard let b = bmr(p), let w = p.weightLb else { return nil }
        let d = p.workoutsPerWeek
        let factor = d >= 6 ? 1.55 : d >= 3 ? 1.45 : d >= 1 ? 1.375 : 1.2
        let tdee = b * factor
        let adjust: Double
        switch p.goal {
        case .lose: adjust = -500 * p.pace
        case .recomp: adjust = -250
        case .maintain: adjust = 0
        case .gain: adjust = 250
        }
        let calories = max(calorieFloor, tdee + adjust)
        let perLb = p.goal == .maintain ? 0.7 : 0.85
        var ref = w
        if let g = p.goalWeightLb, p.goal != .gain { ref = min(w, max(g, w * 0.85)) }
        var weeks: Int?
        if let g = p.goalWeightLb {
            let diff = abs(w - g)
            let rate: Double = p.goal == .lose ? p.pace : (p.goal == .maintain ? 0 : 0.5)
            if rate > 0, diff > 0.5 { weeks = Int((diff / rate).rounded(.up)) }
        }
        return Targets(bmr: b, maintenance: tdee, calories: calories, protein: ref * perLb, weeksToGoal: weeks)
    }

    /// Calories burned for a day. Oura's total already includes resting burn and the workouts it detected;
    /// workouts you add by hand are added on top.
    static func burned(day: String, oura: OuraDay?, workouts: [WorkoutEntry], health: HealthBurn?, profile: Profile) -> Burn {
        let extra = workouts.filter { !$0.fromOura }.reduce(0) { $0 + ($1.kcal ?? 0) }
        let plus = extra > 0 ? " + your workouts" : ""
        if let total = oura?.totalCal, total > 0 {
            return Burn(kcal: total + extra, source: "Oura" + plus)
        }
        let frac = Day.elapsedFraction(day)
        let restingSoFar = bmr(profile).map { $0 * frac }
        if let h = health, h.active + h.basal > 0 {
            let resting = h.basal > 0 ? h.basal : (restingSoFar ?? 0)
            return Burn(kcal: resting + h.active + extra, source: "Apple Health" + (h.basal > 0 ? "" : " + estimated resting") + plus)
        }
        if let r = restingSoFar {
            let active = oura?.activeCal ?? 0
            return Burn(kcal: r + active + extra, source: "estimated resting" + (active > 0 ? " + Oura active" : "") + plus)
        }
        if extra > 0 { return Burn(kcal: extra, source: "your workouts only") }
        return Burn(kcal: nil, source: "")
    }
}
