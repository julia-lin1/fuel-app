import SwiftUI

struct GoalsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var oura: OuraClient
    @AppStorage("ouraClientID") private var clientID = ""
    @AppStorage("ouraRedirectURI") private var redirectURI = ""
    @State private var anthropicKey = ""
    @State private var hasKey = AIClient.hasKey
    @State private var connecting = false
    @State private var ouraMessage: String?
    @State private var healthMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Goal") {
                    Picker("Goal", selection: $state.profile.goal) {
                        ForEach(Profile.Goal.allCases) { Text($0.label).tag($0) }
                    }
                    if state.profile.goal == .lose {
                        Picker("Pace", selection: $state.profile.pace) {
                            Text("Gentle (0.5 lb/wk)").tag(0.5)
                            Text("Steady (1 lb/wk)").tag(1.0)
                            Text("Fast (1.5 lb/wk)").tag(1.5)
                        }
                    }
                    Stepper("Workouts per week: \(state.profile.workoutsPerWeek)", value: $state.profile.workoutsPerWeek, in: 0...14)
                    TextField("Other goals (e.g. hip thrust 100 lb)", text: $state.profile.note)
                }

                Section("You") {
                    Picker("Sex", selection: $state.profile.female) {
                        Text("Female").tag(true)
                        Text("Male").tag(false)
                    }
                    num("Age", value: Binding(get: { state.profile.age.map(Double.init) }, set: { state.profile.age = $0.map { Int($0) } }))
                    num("Height (in)", value: $state.profile.heightIn)
                    num("Weight (lb)", value: $state.profile.weightLb)
                    num("Goal weight (lb)", value: $state.profile.goalWeightLb)
                }

                Section {
                    if let t = state.targets {
                        row("Daily calorie target", "\(t.calories.kcal) kcal")
                        row("Daily protein target", "\(t.protein.kcal) g")
                        if let w = t.weeksToGoal { row("To goal weight", "\(w) weeks") }
                    } else {
                        Text("Add age, height and weight to get your targets.").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Targets")
                } footer: {
                    if let t = state.targets {
                        Text("Resting burn about \(t.bmr.kcal) kcal, typical day about \(t.maintenance.kcal) kcal (Mifflin-St Jeor × activity). The target never goes below 1,200 kcal.")
                    }
                }

                Section {
                    TextField("Oura client ID", text: $clientID)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button {
                        Task { await connectOura() }
                    } label: {
                        HStack {
                            Text(oura.isConnected ? "Reconnect Oura" : "Connect Oura")
                            Spacer()
                            if connecting { ProgressView() }
                        }
                    }
                    .disabled(clientID.isEmpty || connecting)
                    if oura.isConnected, let e = oura.expiresAt {
                        Text("Connected until \(e.formatted(date: .abbreviated, time: .omitted))").font(.footnote).foregroundStyle(.secondary)
                        Button("Disconnect Oura", role: .destructive) { oura.disconnect() }
                    }
                    if let ouraMessage { Text(ouraMessage).font(.footnote).foregroundStyle(Theme.accent) }
                    DisclosureGroup("Advanced") {
                        TextField(OuraClient.defaultRedirect, text: $redirectURI)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Text("Redirect URI. Must match your Oura app exactly. Leave empty for \(OuraClient.defaultRedirect).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Oura")
                } footer: {
                    Text("Oura sign-ins last about 30 days. When it expires, tap Reconnect Oura.")
                }

                Section {
                    Button("Allow Apple Health") {
                        Task {
                            do { try await HealthStore.shared.requestAccess(); healthMessage = "If nothing appeared, manage access in Settings → Health → Data Access & Devices → Fuel." }
                            catch { healthMessage = error.localizedDescription }
                            await state.refreshHealthWeek(ending: state.day)
                        }
                    }
                    if let healthMessage { Text(healthMessage).font(.footnote).foregroundStyle(.secondary) }
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Reads calories burned when Oura has no total, and saves the food you log to Health.")
                }

                Section {
                    if hasKey {
                        HStack {
                            Text("Anthropic key saved")
                            Spacer()
                            Button("Remove", role: .destructive) {
                                Keychain.set(nil, for: "anthropicKey"); hasKey = false
                            }
                        }
                    } else {
                        SecureField("sk-ant-…", text: $anthropicKey)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Save key") {
                            Keychain.set(anthropicKey.trimmingCharacters(in: .whitespacesAndNewlines), for: "anthropicKey")
                            anthropicKey = ""; hasKey = AIClient.hasKey
                        }
                        .disabled(anthropicKey.isEmpty)
                    }
                } header: {
                    Text("AI estimates and coach")
                } footer: {
                    Text("Optional. Create a key at console.anthropic.com. It's stored in this phone's Keychain and billed to your Anthropic account.")
                }
            }
            .navigationTitle("Goals")
        }
    }

    private func connectOura() async {
        connecting = true
        ouraMessage = nil
        defer { connecting = false }
        do {
            try await oura.connect()
            ouraMessage = "Connected."
            await state.prefillFromOura()
        } catch {
            ouraMessage = error.localizedDescription
        }
    }

    private func num(_ label: String, value: Binding<Double?>) -> some View {
        HStack {
            Text(label)
            TextField("—", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).font(Theme.big(22))
        }
    }
}
