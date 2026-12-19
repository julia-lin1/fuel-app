import Foundation

enum AIError: LocalizedError {
    case noKey, http(Int, String), noJSON
    var errorDescription: String? {
        switch self {
        case .noKey: "Add an Anthropic API key in Goals → Connections."
        case .http(let c, let m): "AI request failed (\(c)): \(m)"
        case .noJSON: "Couldn't read the AI's answer. Try again."
        }
    }
}

struct FoodEstimate {
    let name: String
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
}

struct CoachPlan {
    let headline: String
    let actions: [(title: String, detail: String)]
}

/// Calls the Anthropic Messages API directly with your own key, stored in the Keychain.
enum AIClient {
    static let fastModel = "claude-haiku-5-5"
    static let coachModel = "claude-sonnet-5-5"

    static var hasKey: Bool { Keychain.get("anthropicKey") != nil }

    static func estimate(_ text: String) async throws -> [FoodEstimate] {
        let prompt = """
        You are a nutrition estimator. Estimate calories and macros for what a person ate: \"\"\"\(text)\"\"\"
        Use typical US portion sizes when unstated. Split into separate items if there are several.
        Return only JSON: {"items":[{"name":"short name with portion","kcal":number,"protein":number,"carbs":number,"fat":number}]}. Grams for macros. Whole numbers.
        """
        let j = try await askJSON(model: fastModel, prompt: prompt, maxTokens: 800)
        let items = j["items"] as? [[String: Any]] ?? []
        func n(_ v: Any?) -> Double { max(0, ((v as? NSNumber)?.doubleValue ?? 0).rounded()) }
        return items.prefix(20).map {
            FoodEstimate(name: String((($0["name"] as? String) ?? text).prefix(80)), kcal: n($0["kcal"]), protein: n($0["protein"]), carbs: n($0["carbs"]), fat: n($0["fat"]))
        }
    }

    static func coach(_ data: [String: Any]) async throws -> CoachPlan {
        let payload = (try? JSONSerialization.data(withJSONObject: data, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let prompt = """
        You are a supportive, direct fitness coach. Using this person's data, tell them what to do for the rest of the day to move toward their goal.
        Rules: 3 to 5 actions. Be concrete (foods with rough protein/kcal, training intensity, sleep timing). Base training intensity on readiness, sleep and stress. Never suggest eating under 1,200 kcal a day, skipping meals to compensate, or exercising to "burn off" food. If data is missing, say what to log. Plain, warm, no hype.
        Return only JSON: {"headline":"one short sentence summary","actions":[{"title":"short","detail":"one or two sentences"}]}

        DATA:
        \(payload.prefix(20_000))
        """
        let j = try await askJSON(model: coachModel, prompt: prompt, maxTokens: 1200)
        let acts = (j["actions"] as? [[String: Any]] ?? []).prefix(6).map {
            (title: ($0["title"] as? String) ?? "", detail: ($0["detail"] as? String) ?? "")
        }
        return CoachPlan(headline: (j["headline"] as? String) ?? "Today's plan", actions: Array(acts))
    }

    private static func askJSON(model: String, prompt: String, maxTokens: Int) async throws -> [String: Any] {
        guard let key = Keychain.get("anthropicKey") else { throw AIError.noKey }
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "max_tokens": maxTokens,
            "messages": [["role": "user", "content": prompt]],
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(code) else {
            let msg = ((body["error"] as? [String: Any])?["message"] as? String) ?? "unknown error"
            throw AIError.http(code, msg)
        }
        let text = (body["content"] as? [[String: Any]] ?? [])
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b,
              let obj = try? JSONSerialization.jsonObject(with: Data(text[a...b].utf8)) as? [String: Any]
        else { throw AIError.noJSON }
        return obj
    }
}
