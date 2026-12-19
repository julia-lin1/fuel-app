import SwiftData
import SwiftUI

@main
struct FuelApp: App {
    @StateObject private var state = AppState()
    @StateObject private var oura = OuraClient.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .environmentObject(oura)
                .tint(Theme.accent)
        }
        .modelContainer(for: [FoodEntry.self, WorkoutEntry.self, OuraDay.self])
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TabView {
            TodayView().tabItem { Label("Today", systemImage: "flame") }
            LogView().tabItem { Label("Log", systemImage: "fork.knife") }
            CoachView().tabItem { Label("Coach", systemImage: "sparkles") }
            GoalsView().tabItem { Label("Goals", systemImage: "target") }
        }
        .task { await refresh() }
        .onChange(of: phase) { _, p in if p == .active { Task { await refresh() } } }
        .onChange(of: state.day) { _, d in Task { await state.refreshHealthWeek(ending: d) } }
    }

    private func refresh() async {
        // A new day may have started while the app was in the background.
        if state.day < Day.today, state.day == Day.add(Day.today, -1) { state.day = Day.today }
        try? await HealthStore.shared.requestAccess()
        await state.refreshHealthWeek(ending: state.day)
        let rec = state.ouraDay(state.day, context: context)
        if rec?.syncedAt.map({ Date().timeIntervalSince($0) > 30 * 60 }) ?? true {
            await state.syncOura(state.day, context: context, quiet: true)
        }
    }
}

enum Theme {
    static let accent = Color(red: 1.0, green: 0.29, blue: 0.11)
    static func big(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
}
