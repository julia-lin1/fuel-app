import SwiftData
import SwiftUI

struct LogView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodEntry.createdAt) private var foods: [FoodEntry]
    @Query(sort: \WorkoutEntry.createdAt) private var workouts: [WorkoutEntry]

    @State private var foodText = ""
    @State private var foodKcal = ""
    @State private var estimating = false
    @State private var message: String?
    @State private var woName = ""
    @State private var woMin = ""
    @State private var woKcal = ""
    @FocusState private var focused: Bool

    private var dayFoods: [FoodEntry] { foods.filter { $0.day == state.day } }
    private var dayWorkouts: [WorkoutEntry] { workouts.filter { $0.day == state.day } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DayHeader()
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField(AIClient.hasKey ? "2 eggs, toast with butter, latte" : "What you ate", text: $foodText, axis: .vertical)
                        .focused($focused)
                    HStack {
                        TextField(AIClient.hasKey ? "kcal (optional)" : "kcal", text: $foodKcal)
                            .keyboardType(.numberPad)
                            .focused($focused)
                        Button {
                            Task { await addFood() }
                        } label: {
                            if estimating { ProgressView() } else { Text("Add").bold() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(estimating || (foodText.trimmingCharacters(in: .whitespaces).isEmpty && Double(foodKcal) == nil))
                    }
                    if let message { Text(message).font(.footnote).foregroundStyle(Theme.accent) }
                } header: {
                    Text("Food")
                } footer: {
                    Text(AIClient.hasKey ? "Describe a meal and it's estimated for you, or type the calories yourself." : "Type the calories. Add an Anthropic key in Goals to get estimates from a description.")
                }

                Section {
                    totals
                    ForEach(dayFoods) { f in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.name).font(.body.weight(.semibold))
                                if let p = f.protein {
                                    Text("\(p.kcal)p · \((f.carbs ?? 0).kcal)c · \((f.fat ?? 0).kcal)f\(f.estimated ? " · estimated" : "")")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text("\(f.kcal.kcal) kcal").font(.body.weight(.bold).monospacedDigit())
                        }
                    }
                    .onDelete { idx in
                        for i in idx { deleteFood(dayFoods[i]) }
                    }
                    if dayFoods.isEmpty { Text("Nothing logged yet.").foregroundStyle(.secondary) }
                }

                Section {
                    TextField("Lower body lifting", text: $woName).focused($focused)
                    HStack {
                        TextField("min", text: $woMin).keyboardType(.numberPad).focused($focused)
                        TextField("kcal", text: $woKcal).keyboardType(.numberPad).focused($focused)
                        Button("Add") { addWorkout() }
                            .buttonStyle(.bordered)
                            .disabled(woName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    ForEach(dayWorkouts) { w in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(w.name).font(.body.weight(.semibold))
                                    Text(w.fromOura ? "Oura" : "Added").font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color(.systemGray5), in: Capsule())
                                }
                                if let m = w.minutes { Text("\(m.kcal) min").font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if let k = w.kcal { Text("\(k.kcal) kcal").font(.body.weight(.bold).monospacedDigit()) }
                        }
                    }
                    .onDelete { idx in
                        for i in idx { context.delete(dayWorkouts[i]) }
                        try? context.save()
                    }
                } header: {
                    Text("Workouts")
                } footer: {
                    Text("Oura workouts are already in your burned total. Ones you add here are added on top.")
                }
            }
            .navigationTitle("Log")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
        }
    }

    private var totals: some View {
        let t = state.targets
        let sum: (KeyPath<FoodEntry, Double?>) -> Double = { kp in dayFoods.reduce(0) { $0 + ($1[keyPath: kp] ?? 0) } }
        let kcal = dayFoods.reduce(0) { $0 + $1.kcal }
        return HStack {
            stat(kcal.kcal, t.map { "of \($0.calories.kcal) kcal" } ?? "kcal")
            stat("\(sum(\.protein).kcal)g", t.map { "of \($0.protein.kcal)g protein" } ?? "protein")
            stat("\(sum(\.carbs).kcal)g", "carbs")
            stat("\(sum(\.fat).kcal)g", "fat")
        }
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(Theme.big(26))
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addFood() async {
        let text = foodText.trimmingCharacters(in: .whitespacesAndNewlines)
        let day = state.day
        message = nil
        var entries: [FoodEntry] = []
        if let k = Double(foodKcal) {
            entries = [FoodEntry(day: day, name: text.isEmpty ? "Food" : String(text.prefix(80)), kcal: k)]
        } else if AIClient.hasKey {
            estimating = true
            defer { estimating = false }
            do {
                let items = try await AIClient.estimate(text)
                guard !items.isEmpty else { message = "Couldn't estimate that. Add the kcal or rephrase."; return }
                entries = items.map { FoodEntry(day: day, name: $0.name, kcal: $0.kcal, protein: $0.protein, carbs: $0.carbs, fat: $0.fat, estimated: true) }
            } catch {
                message = error.localizedDescription
                return
            }
        } else {
            message = "Add the calories in the kcal box."
            return
        }
        entries.forEach { context.insert($0) }
        try? context.save()
        foodText = ""
        foodKcal = ""
        focused = false
        for e in entries {
            let ids = await HealthStore.shared.save(food: e)
            e.healthSampleIDs = ids
        }
        try? context.save()
    }

    private func deleteFood(_ f: FoodEntry) {
        let ids = f.healthSampleIDs
        context.delete(f)
        try? context.save()
        Task { await HealthStore.shared.delete(sampleIDs: ids) }
    }

    private func addWorkout() {
        let n = woName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        context.insert(WorkoutEntry(day: state.day, name: String(n.prefix(80)), minutes: Double(woMin), kcal: Double(woKcal), fromOura: false))
        try? context.save()
        woName = ""; woMin = ""; woKcal = ""
        focused = false
    }
}
