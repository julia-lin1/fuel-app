import Foundation

/// Calendar days as "yyyy-MM-dd" strings in the phone's local time zone.
enum Day {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static var today: String { key(Date()) }

    static func key(_ date: Date) -> String {
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    static func date(_ key: String) -> Date {
        formatter.timeZone = .current
        return formatter.date(from: key) ?? Calendar.current.startOfDay(for: Date())
    }

    static func add(_ key: String, _ days: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: days, to: date(key)) ?? date(key)
        return Self.key(d)
    }

    static func label(_ key: String) -> String {
        if key == today { return "Today" }
        if key == add(today, -1) { return "Yesterday" }
        return date(key).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    static func shortWeekday(_ key: String) -> String {
        date(key).formatted(.dateTime.weekday(.abbreviated))
    }

    /// Fraction of the day elapsed: 1 for past days.
    static func elapsedFraction(_ key: String) -> Double {
        guard key == today else { return 1 }
        let start = Calendar.current.startOfDay(for: Date())
        return min(1, max(0, Date().timeIntervalSince(start) / 86_400))
    }
}

extension Double {
    var kcal: String { Int(self.rounded()).formatted() }
}

extension Optional where Wrapped == String {
    var nonEmpty: String? {
        guard let s = self?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }
}
