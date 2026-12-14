import Foundation

enum AppError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let m): m
        }
    }
}

/// ~/Library/Logs/NamazVakti.log — özellikle Aladhan isteklerini takip etmek için.
enum Log {
    private static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/NamazVakti.log")

    static func write(_ message: String) {
        let line = "\(Date.now.formatted(date: .numeric, time: .standard)) \(message)\n"
        guard let handle = try? FileHandle(forWritingTo: url) else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
            return
        }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(line.utf8))
    }
}

enum Fmt {
    static let locale = Locale(identifier: "tr_TR")

    static func time(_ date: Date, _ timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func longDate(_ date: Date, _ timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.dateFormat = "d MMMM yyyy EEEE"
        return f.string(from: date)
    }

    static func monthName(year: Int, month: Int) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = "LLLL yyyy"
        let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
        return f.string(from: date)
    }

    static func shortDateTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale))
    }

    /// "1 sa 12 dk", "34 dk", "<1 dk" (dakika hassasiyeti)
    static func remaining(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int(interval / 60))
        if minutes < 1 { return "<1 dk" }
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) dk" }
        return m == 0 ? "\(h) sa" : "\(h) sa \(m) dk"
    }

    static func dayKey(_ date: Date, _ timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
