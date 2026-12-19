import AuthenticationServices
import Foundation
import UIKit

enum OuraError: LocalizedError {
    case noClientID, cancelled, denied(String), badCallback, notConnected, expired, membership, http(Int)

    var errorDescription: String? {
        switch self {
        case .noClientID: "Add your Oura client ID in Goals → Connections first."
        case .cancelled: "Oura sign-in was cancelled."
        case .denied(let e): "Oura said no: \(e)."
        case .badCallback: "Oura's reply didn't include a sign-in token. Check the redirect URI matches in your Oura app settings."
        case .notConnected: "Connect Oura in Goals → Connections."
        case .expired: "Your Oura connection expired. Tap Reconnect Oura in Goals → Connections."
        case .membership: "Oura refused access. API access needs an active Oura Membership."
        case .http(let c): "Oura request failed (\(c)). Try again in a minute."
        }
    }
}

struct OuraSnapshot {
    var sleepScore: Int?
    var readiness: Int?
    var stressHighMin: Int?
    var recoveryMin: Int?
    var stressSummary: String?
    var steps: Int?
    var activeCal: Double?
    var totalCal: Double?
    var workouts: [(name: String, minutes: Double?, kcal: Double?)] = []
    var missing: [String] = []
}

/// Oura API v2 using the client-side OAuth flow: no client secret and no server.
/// Tokens last about 30 days and can't be refreshed, so the app asks you to reconnect when one expires.
@MainActor
final class OuraClient: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = OuraClient()
    static let callbackScheme = "fuelapp"
    static let defaultRedirect = "fuelapp://oura"

    @Published private(set) var expiresAt: Date?
    private var session: ASWebAuthenticationSession?

    override init() {
        let t = UserDefaults.standard.double(forKey: "ouraExpiresAt")
        expiresAt = t > 0 ? Date(timeIntervalSince1970: t) : nil
        super.init()
    }

    var clientID: String { UserDefaults.standard.string(forKey: "ouraClientID").nonEmpty ?? "" }
    var redirectURI: String { UserDefaults.standard.string(forKey: "ouraRedirectURI").nonEmpty ?? Self.defaultRedirect }
    var isConnected: Bool { Keychain.get("ouraToken") != nil && (expiresAt ?? .distantPast) > Date() }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.keyWindow }
                .first ?? ASPresentationAnchor()
        }
    }

    func connect() async throws {
        guard !clientID.isEmpty else { throw OuraError.noClientID }
        let state = UUID().uuidString
        var c = URLComponents(string: "https://cloud.ouraring.com/oauth/authorize")!
        c.queryItems = [
            URLQueryItem(name: "response_type", value: "token"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: "personal daily workout"),
            URLQueryItem(name: "state", value: state),
        ]
        let url = c.url!

        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: Self.callbackScheme) { url, error in
                if let url { cont.resume(returning: url) }
                else if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { cont.resume(throwing: OuraError.cancelled) }
                else { cont.resume(throwing: error ?? OuraError.badCallback) }
            }
            s.presentationContextProvider = self
            s.prefersEphemeralWebBrowserSession = false
            self.session = s
            if !s.start() { cont.resume(throwing: OuraError.badCallback) }
        }
        session = nil

        let raw = callback.fragment ?? callback.query ?? ""
        var p: [String: String] = [:]
        for pair in raw.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { p[kv[0]] = kv[1].removingPercentEncoding ?? kv[1] }
        }
        if let e = p["error"] { throw OuraError.denied(e) }
        guard p["state"] == state, let token = p["access_token"], !token.isEmpty else { throw OuraError.badCallback }
        let seconds = Double(p["expires_in"] ?? "") ?? 2_592_000
        Keychain.set(token, for: "ouraToken")
        let exp = Date().addingTimeInterval(seconds)
        UserDefaults.standard.set(exp.timeIntervalSince1970, forKey: "ouraExpiresAt")
        expiresAt = exp
    }

    func disconnect() {
        Keychain.set(nil, for: "ouraToken")
        UserDefaults.standard.removeObject(forKey: "ouraExpiresAt")
        expiresAt = nil
    }

    /// Basic body stats from Oura, used to prefill goals.
    func personalInfo() async throws -> [String: Any] {
        try await get("personal_info", [:])
    }

    func day(_ key: String) async throws -> OuraSnapshot {
        guard Keychain.get("ouraToken") != nil else { throw OuraError.notConnected }
        if (expiresAt ?? .distantPast) <= Date() { throw OuraError.expired }
        // Nights are dated by the day you wake up; pad the window and pick the exact day.
        let range = ["start_date": Day.add(key, -1), "end_date": Day.add(key, 1)]
        let names = ["daily_sleep", "daily_readiness", "daily_stress", "daily_activity", "workout"]

        var results: [String: [[String: Any]]] = [:]
        var failures: [String: Error] = [:]
        await withTaskGroup(of: (String, Result<[String: Any], Error>).self) { group in
            for n in names {
                group.addTask { @MainActor in
                    do { return (n, .success(try await self.get(n, range))) } catch { return (n, .failure(error)) }
                }
            }
            for await (n, r) in group {
                switch r {
                case .success(let j): results[n] = j["data"] as? [[String: Any]] ?? []
                case .failure(let e): failures[n] = e
                }
            }
        }
        if failures.count == names.count, let first = failures.values.first { throw first }

        func rec(_ n: String) -> [String: Any]? { results[n]?.first { ($0["day"] as? String) == key } }
        func int(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }
        func dbl(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
        func minutes(_ v: Any?) -> Int? { dbl(v).map { Int(($0 / 60).rounded()) } }

        var s = OuraSnapshot()
        s.sleepScore = int(rec("daily_sleep")?["score"])
        s.readiness = int(rec("daily_readiness")?["score"])
        let st = rec("daily_stress")
        s.stressHighMin = minutes(st?["stress_high"])
        s.recoveryMin = minutes(st?["recovery_high"])
        s.stressSummary = st?["day_summary"] as? String
        let ac = rec("daily_activity")
        s.steps = int(ac?["steps"])
        s.activeCal = dbl(ac?["active_calories"])
        s.totalCal = dbl(ac?["total_calories"])
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        func parse(_ v: Any?) -> Date? { (v as? String).flatMap { iso.date(from: $0) ?? isoPlain.date(from: $0) } }
        s.workouts = (results["workout"] ?? []).filter { ($0["day"] as? String) == key }.map { w in
            let name = ((w["activity"] as? String) ?? "Workout").replacingOccurrences(of: "_", with: " ").capitalized
            var mins: Double?
            if let a = parse(w["start_datetime"]), let b = parse(w["end_datetime"]) { mins = (b.timeIntervalSince(a) / 60).rounded() }
            return (name: name, minutes: mins, kcal: dbl(w["calories"]))
        }
        s.missing = failures.keys.sorted()
        return s
    }

    private func get(_ path: String, _ params: [String: String]) async throws -> [String: Any] {
        guard let token = Keychain.get("ouraToken") else { throw OuraError.notConnected }
        var c = URLComponents(string: "https://api.ouraring.com/v2/usercollection/\(path)")!
        if !params.isEmpty { c.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: c.url!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        switch code {
        case 200..<300:
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        case 401:
            disconnect()
            throw OuraError.expired
        case 403:
            throw OuraError.membership
        default:
            throw OuraError.http(code)
        }
    }
}
