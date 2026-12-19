import SwiftData
import SwiftUI

struct CoachView: View {
    @EnvironmentObject var state: AppState
    @Query(sort: \FoodEntry.createdAt) private var foods: [FoodEntry]
    @Query(sort: \WorkoutEntry.createdAt) private var workouts: [WorkoutEntry]
    @Query private var ouraDays: [OuraDay]
    @State private var plan: CoachPlan?
    @State private var madeAt: Date?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("What to do next").font(Theme.big(40))
                    Button {
                        Task { await run() }
                    } label: {
                        HStack {
                            if loading { ProgressView().tint(.white) }
                            Text(loading ? "Thinking…" : "Get today's plan").bold()
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(loading || !AIClient.hasKey)

                    VStack(alignment: .leading, spacing: 14) {
                        if let plan {
                            Text(plan.headline).font(Theme.big(28))
                            ForEach(Array(plan.actions.enumerated()), id: \.offset) { i, a in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(i + 1)").font(Theme.big(22)).foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(a.title).bold()
                                        Text(a.detail)
                                    }
                                }
                            }
                        } else {
                            Text(AIClient.hasKey ? "Your plan shows up here" : "The coach needs an Anthropic API key").font(Theme.big(28))
                            Text(AIClient.hasKey
                                 ? "Log what you've eaten and sync Oura, then tap the button. The coach looks at your intake, burn, sleep, readiness, stress and goal, and tells you what to eat and how hard to train for the rest of the day."
                                 : "Add one in Goals → Connections. It's billed to your Anthropic account, about a cent per plan.")
                        }
                        if let error { Text(error).foregroundStyle(Theme.accent) }
                        Text((madeAt.map { "Made \($0.formatted(date: .omitted, time: .shortened)) · " } ?? "") + "Guidance only, not medical advice.")
                            .font(.caption).opacity(0.7)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(Color(.systemBackground))
                    .background(Color.primary, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(20)
            }
        }
    }

    private func run() async {
        loading = true
        error = nil
        defer { loading = false }
        let day = state.day
        let p = state.profile
        let t = state.targets
        let dayFoods = foods.filter { $0.day == day }
        let dayWorkouts = workouts.filter { $0.day == day }
        let o = ouraDays.first { $0.day == day }
        let b = Energy.burned(day: day, oura: o, workouts: dayWorkouts, health: state.health[day], profile: p)
        func r(_ v: Double) -> Int { Int(v.rounded()) }

        var hist: [[String: Any]] = []
        for i in 1...6 {
            let k = Day.add(day, -i)
            let f = foods.filter { $0.day == k }
            let od = ouraDays.first { $0.day == k }
            if f.isEmpty && od == nil { continue }
            hist.append([
                "day": k,
                "eaten": r(f.reduce(0) { $0 + $1.kcal }),
                "protein": r(f.reduce(0) { $0 + ($1.protein ?? 0) }),
                "sleep": od?.sleepScore as Any,
                "readiness": od?.readiness as Any,
                "workouts": workouts.filter { $0.day == k }.map(\.name),
            ])
        }
        var data: [String: Any] = [
            "date": day,
            "localTime": day == Day.today ? Date().formatted(date: .omitted, time: .shortened) : "end of day",
            "goal": [
                "goal": p.goal.label, "paceLbPerWeek": p.pace, "sex": p.female ? "female" : "male",
                "age": p.age as Any, "heightIn": p.heightIn as Any, "weightLb": p.weightLb as Any,
                "goalWeightLb": p.goalWeightLb as Any, "workoutsPerWeek": p.workoutsPerWeek, "otherGoals": p.note,
            ],
            "today": [
                "eatenKcal": r(dayFoods.reduce(0) { $0 + $1.kcal }),
                "protein": r(dayFoods.reduce(0) { $0 + ($1.protein ?? 0) }),
                "carbs": r(dayFoods.reduce(0) { $0 + ($1.carbs ?? 0) }),
                "fat": r(dayFoods.reduce(0) { $0 + ($1.fat ?? 0) }),
                "foods": dayFoods.map { "\($0.name) (\(r($0.kcal)))" },
                "burnedKcal": b.kcal.map(r) as Any,
                "burnSource": b.source,
                "oura": [
                    "sleepScore": o?.sleepScore as Any, "readiness": o?.readiness as Any,
                    "highStressMin": o?.stressHighMin as Any, "stressSummary": o?.stressSummary as Any, "steps": o?.steps as Any,
                ],
                "workouts": dayWorkouts.map { ["name": $0.name, "min": $0.minutes as Any, "kcal": $0.kcal as Any] },
            ],
            "recentDays": hist,
        ]
        if let t { data["targets"] = ["calories": r(t.calories), "protein": r(t.protein), "maintenance": r(t.maintenance)] }

        do {
            plan = try await AIClient.coach(sanitize(data) as? [String: Any] ?? [:])
            madeAt = Date()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Replaces nils hidden inside Any with NSNull so JSONSerialization accepts the payload.
    private func sanitize(_ v: Any) -> Any {
        if let d = v as? [String: Any] { return d.mapValues(sanitize) }
        if let a = v as? [Any] { return a.map(sanitize) }
        let m = Mirror(reflecting: v)
        if m.displayStyle == .optional { return m.children.first.map { sanitize($0.value) } ?? NSNull() }
        return v
    }
}
