import AthkarCore
import Foundation
import Testing

/// «عدّاد الصلاة» (``PrayerActivityItem``): which prayers get a Live Activity, what each shows, and what a sync changes.
struct PrayerActivityTests {
    private let noon = Date(timeIntervalSince1970: 1_798_790_400)

    /// `minutes` after noon.
    private func at(_ minutes: Double) -> Date { noon.addingTimeInterval(minutes * 60) }

    private func prayer(_ prayer: PrayerTime, _ adhan: Double, iqama: Double?) -> PrayerWidgetSnapshot.Prayer {
        .init(prayer: prayer, adhan: at(adhan), iqama: iqama.map { at(adhan + $0) })
    }

    private var snapshot: PrayerWidgetSnapshot {
        PrayerWidgetSnapshot(zone: "Asia/Riyadh", prayers: [
            prayer(.dhuhr, 0, iqama: nil), prayer(.asr, 180, iqama: 20), prayer(.maghrib, 330, iqama: 10),
            prayer(.isha, 420, iqama: 20), prayer(.fajr, 1020, iqama: 25), prayer(.sunrise, 1100, iqama: nil),
            prayer(.dhuhr, 1440, iqama: 20), prayer(.asr, 1620, iqama: 20),
        ])
    }

    private func item(_ prayer: PrayerTime, _ adhan: Double, iqama: Double?, lead: Double = 30) -> PrayerActivityItem {
        PrayerActivityItem(prayer: prayer, adhan: at(adhan), iqama: iqama.map { at(adhan + $0) },
                           start: at(adhan - lead), zone: "Asia/Riyadh")
    }

    // MARK: The plan

    /// The next five prayers, without sunrise, each from its minutes before the adhan to its iqama.
    @Test func plansTheNextFivePrayersWithoutSunrise() {
        let plan = PrayerActivityItem.plan(snapshot, lead: 30, now: at(60))
        #expect(plan == [item(.asr, 180, iqama: 20), item(.maghrib, 330, iqama: 10), item(.isha, 420, iqama: 20),
                         item(.fajr, 1020, iqama: 25), item(.dhuhr, 1440, iqama: 20)])
        #expect(plan.map(\.end) == [at(200), at(340), at(440), at(1045), at(1460)])
        #expect(PrayerActivityItem.plan(snapshot, lead: 30, now: at(60), limit: 2).map(\.prayer) == [.asr, .maghrib])
    }

    @Test func plansNothingWhileOffOrWithoutTimes() {
        #expect(PrayerActivityItem.plan(snapshot, lead: 0, now: at(60)).isEmpty)
        #expect(PrayerActivityItem.plan(nil, lead: 30, now: at(60)).isEmpty)
        #expect(PrayerActivityItem.plan(snapshot, lead: 30, now: at(3000)).isEmpty)
    }

    /// A prayer stays in the plan until its iqama, or ten minutes after the adhan without one.
    @Test func aPrayerStaysUntilItsEnd() {
        #expect(PrayerActivityItem.plan(snapshot, lead: 30, now: at(9)).first?.prayer == .dhuhr)
        #expect(PrayerActivityItem.plan(snapshot, lead: 30, now: at(10)).first?.prayer == .asr)
        #expect(PrayerActivityItem.plan(snapshot, lead: 30, now: at(199)).first?.prayer == .asr)
        #expect(PrayerActivityItem.plan(snapshot, lead: 30, now: at(200)).first?.prayer == .maghrib)
    }

    // MARK: What it shows

    /// The adhan, then the iqama, then «الآن». A stale drawing shows what follows the adhan even when it is prepared
    /// before it.
    @Test func countsToTheAdhanThenTheIqama() {
        let asr = item(.asr, 180, iqama: 20)
        #expect(asr.phase(at: at(150), isStale: false) == .adhan)
        #expect(asr.phase(at: at(150), isStale: true) == .iqama)
        #expect(asr.phase(at: at(180), isStale: false) == .iqama)
        #expect(asr.phase(at: at(200), isStale: true) == .now)
        #expect(item(.dhuhr, 0, iqama: nil).phase(at: at(0), isStale: true) == .now)
        #expect(asr.staleDate(startingAt: at(150)) == at(180))
        #expect(asr.staleDate(startingAt: at(185)) == at(200))
    }

    @Test func aLaterPrayerOutranksAnEarlierOne() {
        #expect(item(.maghrib, 330, iqama: 10).relevance > item(.asr, 180, iqama: 20).relevance)
    }

    /// What ActivityKit does with the attributes: an item read back equals the planned one, so a sync keeps it.
    @Test func anItemSurvivesEncoding() throws {
        let fajr = PrayerActivityItem(prayer: .fajr, adhan: Date(timeIntervalSince1970: 1_798_790_400.123_456),
                                      iqama: nil, start: at(-30), zone: "Asia/Riyadh")
        #expect(try JSONDecoder().decode(PrayerActivityItem.self, from: JSONEncoder().encode(fajr)) == fajr)
    }

    // MARK: A sync

    private func held(_ items: PrayerActivityItem...) -> [HeldPrayerActivity] {
        items.enumerated().map { HeldPrayerActivity(id: "\($0.offset)", item: $0.element) }
    }

    @Test func aSyncKeepsWhatIsHeldAndRequestsTheRest() {
        let asr = item(.asr, 180, iqama: 20), maghrib = item(.maghrib, 330, iqama: 10)
        let change = PrayerActivityChange(held: held(asr), wanted: [asr, maghrib], requested: [asr.key], now: at(60),
                                          canStart: true)
        #expect(change.end.isEmpty)
        #expect(change.request == [maghrib])
    }

    /// Turned off, moved or doubled: what is no longer wanted ends, and a moved prayer is requested again.
    @Test func aSyncEndsWhatIsNotWanted() {
        let asr = item(.asr, 180, iqama: 20), moved = item(.asr, 180, iqama: 25)
        #expect(PrayerActivityChange(held: held(asr), wanted: [], requested: [asr.key], now: at(60), canStart: true).end
            == ["0"])
        let move = PrayerActivityChange(held: held(asr), wanted: [moved], requested: [asr.key], now: at(60),
                                        canStart: true)
        #expect(move.end == ["0"])
        #expect(move.request == [moved])
        let double = PrayerActivityChange(held: held(asr, asr), wanted: [asr], requested: [asr.key], now: at(60),
                                          canStart: true)
        #expect(double.end == ["1"])
        #expect(double.request.isEmpty)
    }

    /// One swiped away while it was on screen stays away; one never requested, or whose iqama moved meanwhile, shows.
    @Test func oneSwipedAwayDoesNotComeBack() {
        let asr = item(.asr, 180, iqama: 20), moved = item(.asr, 180, iqama: 25)
        func request(_ held: [HeldPrayerActivity], _ wanted: PrayerActivityItem, _ requested: Set<String>)
            -> [PrayerActivityItem] {
            PrayerActivityChange(held: held, wanted: [wanted], requested: requested, now: at(170), canStart: true)
                .request
        }
        #expect(request([], asr, [asr.key]).isEmpty)
        #expect(request([], asr, []) == [asr])
        #expect(request(held(asr), moved, [asr.key]) == [moved])
    }

    /// In the background nothing can start, so only the finished ones end.
    @Test func inTheBackgroundOnlyTheFinishedEnd() {
        let asr = item(.asr, 180, iqama: 20), maghrib = item(.maghrib, 330, iqama: 10)
        let moved = item(.maghrib, 331, iqama: 10)
        let change = PrayerActivityChange(held: held(asr, maghrib), wanted: [moved], requested: [], now: at(200),
                                          canStart: false)
        #expect(change.end == ["0"])
        #expect(change.request.isEmpty)
    }
}
