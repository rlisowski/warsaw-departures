import Foundation

public enum DepartureText {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }()

    public static func time(_ date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds < 60 { return "now" }
        if seconds < 15 * 60 { return "\(Int(seconds / 60)) min" }
        if calendar.isDate(date, inSameDayAs: now) { return clock(date) }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow \(clock(date))"
        }
        return "\(calendar.shortWeekdaySymbols[calendar.component(.weekday, from: date) - 1]) \(clock(date))"
    }

    /// 24-hour Warsaw time, such as "22:54".
    public static func clock(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    public static func age(since date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "Updated just now" }
        return minutes < 60 ? "Updated \(minutes) min ago" : "Updated \(minutes / 60) h ago"
    }
}
