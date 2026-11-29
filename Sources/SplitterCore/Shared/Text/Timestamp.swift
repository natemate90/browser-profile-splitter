import Foundation

enum Timestamp {
    static func readable(_ time: Date) -> String {
        formatted(time, as: "yyyy-MM-dd HH:mm:ss")
    }

    static func toTheMinute(_ time: Date) -> String {
        formatted(time, as: "yyyy-MM-dd HH:mm")
    }

    static func compact(_ time: Date) -> String {
        formatted(time, as: "yyyyMMdd-HHmmss")
    }

    static func wholeSeconds(_ time: Date) -> Int {
        Int(time.timeIntervalSince1970)
    }

    private static func formatted(_ time: Date, as pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = pattern
        return formatter.string(from: time)
    }
}
