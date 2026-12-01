import AthkarCore
import Foundation
import XCTest
@testable import AthkarModels

private func at(_ text: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: text)!
}

/// «التقويم»'s model on SQLite: the month's days and completions, read plainly, and its wording. Prayer records an
/// earlier version kept stay in the database and are not shown.
final class CalendarModelTests: XCTestCase {
    @MainActor
    func testTheMonthCountsCompletionsPlainly() throws {
        let support = try PortableTestSupport()
        let model = CalendarModel(repository: support.database.prayerRecords,
                                  report: { XCTFail("Production database read failed: \($0)") },
                                  clock: { (at("2026-10-30T15:00:00.000Z"), TimeZone(identifier: "Asia/Riyadh")!) })
        XCTAssertEqual(model.today, "2026-10-30")
        let stamp = at("2026-10-30T05:00:00.000Z")
        try support.database.writer.write { db in
            try AdhkarDay(localDate: "2026-10-30", period: .morning, completedAt: stamp, completionOrigin: .counters)
                .insert(db)
            try RuqyahDay(localDate: "2026-10-12", completedAt: stamp, completionOrigin: .counters).insert(db)
        }
        // A record kept from the prayer log: still stored, read by nothing on the calendar's screen.
        _ = try support.database.prayerRecords.apply(
            .record(noon: nil), to: PrayerOccurrence(date: "2026-10-30", prayer: .fajr),
            context: PrayerCommandContext(now: stamp, zone: TimeZone(identifier: "Asia/Riyadh")!, scheduledAt: nil,
                                          profileVersion: "-"))
        model.reload()

        let month = try XCTUnwrap(model.month("2026-10"))
        XCTAssertEqual(month.days.count, 31)
        let day = try XCTUnwrap(month.days.first { $0.date == "2026-10-30" })
        XCTAssertEqual(TrackerText.dayDescription(day), "أذكار الصباح")
        let ruqyah = try XCTUnwrap(month.days.first { $0.date == "2026-10-12" })
        XCTAssertEqual(TrackerText.dayDescription(ruqyah), "الرقية")
        let quiet = try XCTUnwrap(month.days.first { $0.date == "2026-10-29" })
        XCTAssertEqual(TrackerText.dayDescription(quiet), "لا تسجيل للأذكار")
        XCTAssertEqual(TrackerText.dayDescription(month.days.last!), "لم يأتِ بعد")
        XCTAssertEqual(TrackerText.month("2026-10"), "أكتوبر ٢٠٢٦")
        XCTAssertEqual(TrackerText.totals(month.totals).map { "\($0.label): \($0.value)" },
                       ["أذكار الصباح: يوم واحد", "أذكار المساء: ٠ أيام", "الرقية: يوم واحد"])
        XCTAssertEqual(TrackerText.totals(PrayerMonthTotals(prayed: 12, morning: 2, evening: 3, ruqyah: 11))
                           .map(\.value), ["يومين", "٣ أيام", "١١ يومًا"])
        XCTAssertTrue(try XCTUnwrap(model.month("2026-11")).days.allSatisfy(\.isFuture))
        XCTAssertNil(model.month("2026-13"))
    }

    /// The calendar's Hijri line and marked days, in Umm al-Qura with the user's offset; nothing but Ramadan, the
    /// two Eids, the days of Hajj and 1 Muharram is listed.
    func testTheCalendarShowsTheHijriMonthsAndTheMarkedDays() {
        XCTAssertEqual(TrackerText.hijriSpan("2026-11", offset: 0), "جمادى الأولى – جمادى الآخرة ١٤٤٨ هـ")
        XCTAssertEqual(TrackerText.hijriSpan("2026-06", offset: 0), "ذو الحجة ١٤٤٧ – محرم ١٤٤٨ هـ")
        XCTAssertEqual(TrackerText.occasions("2026-02", offset: 0), ["رمضان: ١٨ – ٢٨"])
        XCTAssertEqual(TrackerText.occasions("2026-03", offset: 0), ["رمضان: ١ – ١٩", "عيد الفطر: الجمعة ٢٠"])
        XCTAssertEqual(TrackerText.occasions("2026-05", offset: 0),
                       ["يوم التروية: الاثنين ٢٥", "يوم عرفة: الثلاثاء ٢٦", "عيد الأضحى: الأربعاء ٢٧",
                        "أيام التشريق: ٢٨ – ٣٠"])
        XCTAssertEqual(TrackerText.occasions("2026-06", offset: 0), ["بداية السنة الهجرية: الثلاثاء ١٦"])
        XCTAssertEqual(TrackerText.occasions("2026-11", offset: 0), [])
        XCTAssertEqual(TrackerText.occasions("2026-03", offset: 1), ["رمضان: ١ – ١٨", "عيد الفطر: الخميس ١٩"])
        XCTAssertEqual(TrackerText.hijri("2026-03-20", offset: 0), "١ شوال ١٤٤٧ هـ، عيد الفطر")
        XCTAssertEqual(TrackerText.hijri("2026-11-22", offset: 0), "١٢ جمادى الآخرة ١٤٤٨ هـ")
        XCTAssertEqual(TrackerText.weekday("2026-11-20"), "الجمعة")
    }

    /// The calendar's words never score a day.
    func testWordingIsNeutral() {
        var words = TrackerText.weekdays.map(\.name)
        words += TrackerText.totals(PrayerMonthTotals(prayed: 0, morning: 0, evening: 0, ruqyah: 0)).map(\.label)
        words.append(TrackerText.dayDescription(PrayerDaySummary(
            date: "2026-10-29", weekday: 5, isFuture: false, prayed: 0, notApplicable: 0, morning: false,
            evening: false, ruqyah: false)))
        for word in words {
            for judgement in ["فائت", "فاتت", "فات", "تركت", "متروكة", "missed"] {
                XCTAssertFalse(word.contains(judgement), "\(word) contains \(judgement)")
            }
        }
    }
}
