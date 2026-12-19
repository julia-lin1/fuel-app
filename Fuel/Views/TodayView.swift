import SwiftData
import SwiftUI

struct DayHeader: View {
    @EnvironmentObject var state: AppState
    var light = false

    var body: some View {
        HStack {
            Button { state.goTo(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Previous day")
            Spacer()
            Text(Day.label(state.day)).font(.headline)
            Spacer()
            Button { state.goTo(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .disabled(state.day >= Day.today)
                .accessibilityLabel("Next day")
        }
        .foregroundStyle(light ? .white : .primary)
    }
}

struct TodayView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var oura: OuraClient
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodEntry.createdAt) private var foods: [FoodEntry]
    @Query(sort: \WorkoutEntry.createdAt) private var workouts: [WorkoutEntry]
    @Query private var ouraDays: [OuraDay]
    @State private var editing = false

    private var dayFoods: [FoodEntry] { foods.filter { $0.day == state.day } }
    private var eaten: Double { dayFoods.reduce(0) { $0 + $1.kcal } }
    private var protein: Double { dayFoods.reduce(0) { $0 + ($1.protein ?? 0) } }
    private var o: OuraDay? { ouraDays.first { $0.day == state.day } }

    private func burn(_ key: String) -> Burn {
        Energy.burned(day: key, oura: ouraDays.first { $0.day == key }, workouts: workouts.filter { $0.day == key },
                      health: state.health[key], profile: state.profile)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 28) {
                        recovery
                        week
                    }
                    .padding(20)
                }
            }
            .background(Color(.systemBackground))
            .ignoresSafeArea(edges: .top)
            .refreshable { await state.syncOura(state.day, context: context); await state.refreshHealthWeek(ending: state.day) }
            .sheet(isPresented: $editing) { ManualOuraSheet(day: state.day) }
        }
    }

    // MARK: Hero

    private var hero: some View {
        let t = state.targets
        let b = burn(state.day)
        let maxV = max(eaten, b.kcal ?? 0, t?.calories ?? 0, 1)
        return VStack(alignment: .leading, spacing: 14) {
            DayHeader(light: true).padding(.top, 54)
            if let t {
                let left = t.calories - eaten
                Text(left >= 0 ? (state.day == Day.today ? "Left to eat today" : "Left to eat") : "Over target")
                    .font(.subheadline.weight(.semibold)).opacity(0.9)
                Text(left >= 0 ? left.kcal : "+" + (-left).kcal)
                    .font(Theme.big(96)).minimumScaleFactor(0.5).lineLimit(1)
                Text("of \(t.calories.kcal) kcal · protein \(protein.kcal) of \(t.protein.kcal) g")
                    .font(.subheadline)
            } else {
                Text("Eaten").font(.subheadline.weight(.semibold)).opacity(0.9)
                Text(eaten.kcal).font(Theme.big(96))
                Text("Set your goals to get a daily target.").font(.subheadline)
            }
            bar("Eaten", eaten, maxV, fill: .white)
            bar("Burned", b.kcal, maxV, fill: .black)
            if let k = b.kcal {
                let net = eaten - k
                Text("\(net <= 0 ? "\((-net).kcal) kcal deficit" : "\(net.kcal) kcal surplus") · burn from \(b.source)")
                    .font(.footnote.weight(.semibold))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accent)
    }

    private func bar(_ label: String, _ v: Double?, _ maxV: Double, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(v.map { "\($0.kcal) kcal" } ?? "—")
            }
            .font(.subheadline.weight(.semibold))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.2))
                    RoundedRectangle(cornerRadius: 6).fill(fill).frame(width: g.size.width * CGFloat(min(1, (v ?? 0) / maxV)))
                }
            }
            .frame(height: 22)
        }
    }

    // MARK: Recovery

    private var recovery: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recovery").font(Theme.big(32))
                    Text(freshness).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Edit") { editing = true }.buttonStyle(.bordered)
                Button {
                    Task { await state.syncOura(state.day, context: context) }
                } label: {
                    if state.syncing { ProgressView() } else { Text("Sync") }
                }
                .buttonStyle(.borderedProminent)
                .disabled(state.syncing)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                tile("Sleep score", o?.sleepScore.map(String.init), meter: o?.sleepScore, note: o?.sleepScore.map { $0 >= 85 ? "Optimal" : $0 >= 70 ? "Good" : "Pay attention" })
                tile("Readiness", o?.readiness.map(String.init), meter: o?.readiness, note: o?.readiness.map { $0 >= 85 ? "Ready to push" : $0 >= 70 ? "Train normally" : "Go easy today" })
                tile("Stress", o?.stressHighMin.map { "\($0)m" } ?? o?.stressSummary?.capitalized, meter: nil,
                     note: o?.stressHighMin != nil ? ["high stress", o?.stressSummary, o?.recoveryMin.map { "\($0)m restored" }].compactMap { $0 }.joined(separator: " · ") : nil)
                tile("Steps", o?.steps.map { $0.formatted() }, meter: nil, note: o?.activeCal.map { "\($0.kcal) active kcal" })
            }
            if let m = state.syncMessage {
                Text(m).font(.footnote).foregroundStyle(Theme.accent)
            }
            if !oura.isConnected {
                Text("Connect Oura in the Goals tab.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var freshness: String {
        guard let o else { return "From your Oura ring" }
        if let s = o.syncedAt { return "Synced \(s.formatted(date: .omitted, time: .shortened))" + (o.manual ? " · edited" : "") }
        return o.manual ? "Entered by hand" : "From your Oura ring"
    }

    private func tile(_ title: String, _ value: String?, meter: Int?, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            Text(value ?? "—").font(Theme.big(40)).lineLimit(1).minimumScaleFactor(0.5)
            if let meter {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(.systemGray5))
                        Capsule().fill(Theme.accent).frame(width: g.size.width * CGFloat(meter) / 100)
                    }
                }
                .frame(height: 5)
            }
            Text(note ?? " ").font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Week

    private var week: some View {
        let keys = (0..<7).reversed().map { Day.add(state.day, -$0) }
        let rows: [WeekRow] = keys.map { k in
            let e = foods.filter { $0.day == k }.reduce(0) { $0 + $1.kcal }
            let hasData = e > 0 || ouraDays.contains { $0.day == k && ($0.totalCal ?? 0) > 0 } || workouts.contains { $0.day == k }
            return WeekRow(key: k, eaten: e, burned: hasData ? burn(k).kcal : nil)
        }
        let maxV = max(1, rows.map { max($0.eaten, $0.burned ?? 0) }.max() ?? 1)
        let logged = rows.filter { $0.eaten > 0 && $0.burned != nil }
        let net = logged.reduce(0) { $0 + $1.eaten - ($1.burned ?? 0) }
        return VStack(alignment: .leading, spacing: 10) {
            Text(logged.isEmpty ? "Last 7 days" : net <= 0 ? "\((-net).kcal) kcal under what you burned this week" : "\(net.kcal) kcal over what you burned this week")
                .font(Theme.big(28))
            HStack(spacing: 14) {
                Label("Eaten", systemImage: "square.fill").foregroundStyle(Theme.accent)
                Label("Burned", systemImage: "square.fill").foregroundStyle(.primary)
            }
            .font(.caption)
            ForEach(rows) { r in
                HStack(spacing: 10) {
                    Text(Day.shortWeekday(r.key)).font(.footnote).frame(width: 36, alignment: .leading)
                    GeometryReader { g in
                        VStack(alignment: .leading, spacing: 3) {
                            Capsule().fill(Theme.accent).frame(width: g.size.width * CGFloat(r.eaten / maxV), height: 9)
                            Capsule().fill(Color.primary).frame(width: g.size.width * CGFloat((r.burned ?? 0) / maxV), height: 9)
                        }
                    }
                    .frame(height: 21)
                    Text(r.summary)
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .frame(width: 60, alignment: .trailing)
                }
            }
        }
    }
}

struct ManualOuraSheet: View {
    let day: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var state: AppState
    @State private var sleep = ""
    @State private var ready = ""
    @State private var stress = ""
    @State private var steps = ""
    @State private var total = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Enter by hand for \(Day.label(day))") {
                    field("Sleep score", $sleep)
                    field("Readiness", $ready)
                    field("High-stress minutes", $stress)
                    field("Steps", $steps)
                    field("Total calories burned", $total)
                }
            }
            .navigationTitle("Recovery")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .onAppear(perform: load)
        }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label)
            TextField("—", text: text).keyboardType(.numberPad).multilineTextAlignment(.trailing)
        }
    }

    private func load() {
        guard let o = state.ouraDay(day, context: context) else { return }
        sleep = o.sleepScore.map(String.init) ?? ""
        ready = o.readiness.map(String.init) ?? ""
        stress = o.stressHighMin.map(String.init) ?? ""
        steps = o.steps.map(String.init) ?? ""
        total = o.totalCal.map { String(Int($0)) } ?? ""
    }

    private func save() {
        let o = state.ouraDay(day, context: context) ?? {
            let n = OuraDay(day: day)
            context.insert(n)
            return n
        }()
        o.sleepScore = Int(sleep)
        o.readiness = Int(ready)
        o.stressHighMin = Int(stress)
        o.steps = Int(steps)
        o.totalCal = Double(total)
        o.manual = true
        try? context.save()
        dismiss()
    }
}

struct WeekRow: Identifiable {
    let key: String
    let eaten: Double
    let burned: Double?
    var id: String { key }

    var summary: String {
        guard eaten > 0 else { return "—" }
        guard let b = burned else { return eaten.kcal }
        let net = eaten - b
        return (net > 0 ? "+" : "−") + abs(net).kcal
    }
}
