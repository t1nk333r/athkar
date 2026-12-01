import AthkarCore
import Foundation
import Observation

/// «التقويم»'s model: today in the prayer times' zone, and the calendar month read with the adhkar and ruqyah
/// completions. The app no longer records prayers; the `prayer_records` rows a user kept stay in the database and in
/// backups (spec/tracker/tracker.md), and nothing on screen reads them.
@MainActor
@Observable
final class CalendarModel {
    /// Bumped by ``reload()``, so views reading a month refresh.
    private(set) var revision = 0

    private let repository: PrayerRecordRepository
    private let report: (any Error) -> Void
    /// The clock and the zone the calendar's dates are in: the prayer times' zone.
    private let clock: @MainActor () -> (now: Date, zone: TimeZone)

    init(repository: PrayerRecordRepository, report: @escaping (any Error) -> Void,
         clock: @escaping @MainActor () -> (now: Date, zone: TimeZone)) {
        self.repository = repository
        self.report = report
        self.clock = clock
    }

    /// The civil date of now in the calendar's zone.
    var today: String {
        let (now, zone) = clock()
        return SessionCalendar.localDate(of: now, in: zone)
    }

    /// The completions changed elsewhere (an import, «حذف كل البيانات»): read them again.
    func reload() {
        revision += 1
    }

    /// The calendar summary of `month` (`YYYY-MM`), read with the adhkar and ruqyah completions.
    func month(_ month: String) -> PrayerCalendarMonth? {
        _ = revision
        do {
            return try repository.month(month, today: today)
        } catch {
            report(error)
            return nil
        }
    }
}
