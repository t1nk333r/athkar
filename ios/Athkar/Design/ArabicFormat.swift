import Foundation

/// Number, time and count wording as the PWAs produce them with `Intl` in the `ar-EG` locale.
enum ArabicFormat {
    /// `Intl.NumberFormat("ar-EG", { useGrouping: false })`: Arabic-Indic digits, no grouping.
    static func number(_ value: Int) -> String {
        String(String(value).unicodeScalars.map { scalar -> Character in
            guard let digit = scalar.properties.numericType == .decimal ? scalar.properties.numericValue : nil
            else { return Character(scalar) }
            return Character(Unicode.Scalar(0x0660 + UInt32(digit))!)
        })
    }

    /// `Intl.DateTimeFormat("ar-EG", { hour: "numeric", minute: "2-digit" })`, e.g. «٥:٠٣ م».
    static func time(_ instant: Date, in zone: TimeZone = .current) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).hour().minute()
        style.timeZone = zone
        return instant.formatted(style)
    }

    /// `Intl.DateTimeFormat("ar-EG", { weekday: "short", day: "numeric", month: "short" })` of an instant, e.g.
    /// «الأحد، ٤ أكتوبر».
    static func shortDate(_ instant: Date, in zone: TimeZone = .current) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).weekday(.abbreviated).day().month(.abbreviated)
        style.timeZone = zone
        return instant.formatted(style)
    }

    /// `historyDateLabel(date)`: a local date (`YYYY-MM-DD`) as ``shortDate(_:in:)`` shows it, at its noon.
    static func shortDate(localDate: String) -> String {
        let parts = localDate.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        guard parts.count == 3,
              let noon = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return localDate }
        return shortDate(noon, in: .current)
    }

    /// `dayCountLabel(count)` in both PWAs.
    static func dayCount(_ count: Int) -> String {
        switch count {
        case 1: "يوم واحد"
        case 2: "يومين"
        case ...10: "\(number(count)) أيام"
        default: "\(number(count)) يومًا"
        }
    }

    /// A time left in whole minutes, worded to follow «بعد»: «دقيقة», «دقيقتين», «٣ دقائق», «١١ دقيقة», «ساعة»,
    /// «ساعتين و٥ دقائق», «٣ ساعات ودقيقة». `total` is at least 1.
    static func minutesLeft(_ total: Int) -> String {
        let hours = total / 60
        let minutes = total % 60
        let hourWords = counted(hours, one: "ساعة", two: "ساعتين", few: "ساعات", many: "ساعة")
        let minuteWords = counted(minutes, one: "دقيقة", two: "دقيقتين", few: "دقائق", many: "دقيقة")
        if hours == 0 { return minuteWords }
        if minutes == 0 { return hourWords }
        return hourWords + " و" + minuteWords
    }

    /// A time left worded to follow «بعد», as ``minutesLeft(_:)`` under a day; from a day on, in days and whole hours:
    /// «يوم»، «يوم و٣ ساعات»، «يومين وساعة»، «٣ أيام». `total` is in minutes and at least 1.
    static func timeLeft(minutes total: Int) -> String {
        let day = 24 * 60
        guard total >= day else { return minutesLeft(total) }
        let days = total / day
        let hours = total % day / 60
        let dayWords = counted(days, one: "يوم", two: "يومين", few: "أيام", many: "يومًا")
        if hours == 0 { return dayWords }
        return dayWords + " و" + counted(hours, one: "ساعة", two: "ساعتين", few: "ساعات", many: "ساعة")
    }

    /// Minutes and seconds left, «١٤:٥٩», «٠:٠٥».
    static func countdown(seconds total: Int) -> String {
        let seconds = max(0, total)
        return "\(number(seconds / 60)):\(number(seconds % 60 / 10))\(number(seconds % 10))"
    }

    private static func counted(_ count: Int, one: String, two: String, few: String, many: String) -> String {
        switch count {
        case 1: one
        case 2: two
        case 3...10: "\(number(count)) \(few)"
        default: "\(number(count)) \(many)"
        }
    }
}
