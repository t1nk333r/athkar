import Foundation

/// When the Asr or Isha under way leaves its time (spec/night/exit.md), after the hadith of 'Abdullah ibn 'Amr
/// (Muslim 612): «وَوَقْتُ صَلَاةِ الْعَصْرِ مَا لَمْ تَصْفَرَّ الشَّمْسُ … وَوَقْتُ صَلَاةِ الْعِشَاءِ إِلَى نِصْفِ اللَّيْلِ الْأَوْسَطِ».
///
/// Asr's chosen time ends at the yellowing, the schedule's estimate (``PrayerSchedule/yellowing``); from it until
/// Maghrib is the necessity time. With the Hanafi school, whose Asr begins at about that estimate, or without a
/// yellowing, Asr has no chosen window here and runs to Maghrib. Isha's chosen time ends at ``Midnight``; what follows
/// it is disputed, so after midnight only the end is named.
public struct PrayerExit: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// Inside the chosen time; `at` is its end: Asr's yellowing or Isha's midnight.
        case chosen
        /// Asr after the yellowing; `at` is Maghrib.
        case necessity
        /// Asr without a chosen window; `at` is Maghrib.
        case whole
        /// Isha after midnight; `at` is the midnight that ended its chosen time, already past.
        case chosenEnded
    }

    public let prayer: PrayerTime
    public let phase: Phase
    public let at: Date

    public init(prayer: PrayerTime, phase: Phase, at: Date) {
        self.prayer = prayer
        self.phase = phase
        self.at = at
    }

    /// `at` is the yellowing, which is estimated.
    public var isEstimate: Bool { prayer == .asr && phase == .chosen }

    /// The Asr or Isha whose time `now` is in, in `zone`. Asr is from its adhan (start included) until Maghrib, on the
    /// civil date of `now`; a clamped Asr has none. Isha is from its adhan until the next Fajr: before today's Fajr,
    /// yesterday's Isha. `nil` at any other time, or when a bounding time cannot be computed.
    public static func at(_ now: Date, in zone: TimeZone, asrSchool: AsrSchool,
                          schedule: (String) -> PrayerSchedule?) -> PrayerExit? {
        let today = SessionCalendar.localDate(of: now, in: zone)
        guard let todaySchedule = schedule(today) else { return nil }
        if !todaySchedule.asrClamped, let asr = todaySchedule.asr, let maghrib = todaySchedule.maghrib,
           asr <= now, now < maghrib {
            if asrSchool == .standard, let yellowing = todaySchedule.yellowing, asr < yellowing {
                return now < yellowing
                    ? PrayerExit(prayer: .asr, phase: .chosen, at: yellowing)
                    : PrayerExit(prayer: .asr, phase: .necessity, at: maghrib)
            }
            return PrayerExit(prayer: .asr, phase: .whole, at: maghrib)
        }
        // The night's day: yesterday before today's Fajr, else today.
        let day: String
        if let fajr = todaySchedule.fajr, now < fajr {
            guard let yesterday = LocalDate.adding(-1, to: today) else { return nil }
            day = yesterday
        } else {
            day = today
        }
        guard let isha = schedule(day)?.isha, isha <= now,
              let midnight = Midnight.night(after: day, times: { schedule($0).map(NightTimes.init) }),
              isha < midnight.at
        else { return nil }
        return PrayerExit(prayer: .isha, phase: now < midnight.at ? .chosen : .chosenEnded, at: midnight.at)
    }
}
