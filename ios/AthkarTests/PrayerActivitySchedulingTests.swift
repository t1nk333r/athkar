import AthkarCore
import AVFoundation
import XCTest
@testable import Athkar

/// «عدّاد الصلاة»: the prayer times and the setting decide which Live Activities the app hands to iOS
/// (``PrayerTimesModel``, ``PrayerActivityScheduler``).
final class PrayerActivitySchedulingTests: XCTestCase {
    @MainActor
    private func makeModel(_ support: NativeTestSupport, located: Bool = true) throws
        -> (PrayerTimesModel, RecordingActivities) {
        if located {
            try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                               source: .manual, updatedAt: nil))
        }
        let model = try PrayerTimesModel(database: support.database, widget: RecordingPrayerWidget(), report: { _ in })
        let activities = RecordingActivities()
        model.activities = activities
        return (model, activities)
    }

    /// Off at first. Turned on, the next five prayers are scheduled and the setting is stored; turned off, none is left.
    @MainActor
    func testTheSettingSchedulesAndEndsTheActivities() async throws {
        let support = try NativeTestSupport()
        let (model, activities) = try makeModel(support)
        XCTAssertEqual(model.activityLead, 0)
        model.publishWidget()
        await model.activityTask?.value
        XCTAssertEqual(activities.syncs.last, [])

        model.setActivityLead(30)
        await model.activityTask?.value
        XCTAssertEqual(try support.database.settings.value(for: .prayerActivity), 30)
        let planned = try XCTUnwrap(activities.syncs.last)
        XCTAssertEqual(planned.count, PrayerActivityItem.limit)
        XCTAssertEqual(Set(planned.map(\.prayer)), [.fajr, .dhuhr, .asr, .maghrib, .isha])
        XCTAssertTrue(planned.allSatisfy { $0.adhan.timeIntervalSince($0.start) == 30 * 60 && $0.zone == "Asia/Riyadh" })
        XCTAssertEqual(model.heldActivities, planned)

        model.setActivityLead(0)
        await model.activityTask?.value
        XCTAssertEqual(activities.syncs.last, [])
        XCTAssertEqual(model.heldActivities, [])
    }

    /// A moved iqama moves the activities; without a city there are none.
    @MainActor
    func testTheActivitiesFollowTheTimes() async throws {
        let support = try NativeTestSupport()
        let (model, activities) = try makeModel(support)
        model.setActivityLead(15)
        await model.activityTask?.value
        model.setIqama(40, for: .asr)
        await model.activityTask?.value
        let asr = try XCTUnwrap(activities.syncs.last?.first { $0.prayer == .asr })
        XCTAssertEqual(asr.iqama, asr.adhan.addingTimeInterval(40 * 60))

        for city in model.cities { model.delete(city) }
        await model.activityTask?.value
        XCTAssertEqual(activities.syncs.last, [])
    }

    /// Calls made while a sync runs become one more sync, with the last plan.
    @MainActor
    func testSyncsRunOneAtATimeAndTheLastPlanWins() async throws {
        let support = try NativeTestSupport()
        let (model, activities) = try makeModel(support)
        model.setActivityLead(10)
        model.setActivityLead(45)
        model.setActivityLead(60)
        await model.activityTask?.value
        XCTAssertEqual(activities.overlaps, 0)
        XCTAssertEqual(activities.syncs.count, 1)
        XCTAssertTrue(activities.syncs.last?.allSatisfy { $0.adhan.timeIntervalSince($0.start) == 60 * 60 } ?? false)
    }

    /// The system's switch for the app is shown; where nothing can be scheduled the section is hidden.
    @MainActor
    func testTheSystemSwitchIsRead() throws {
        let support = try NativeTestSupport()
        let (model, activities) = try makeModel(support, located: false)
        XCTAssertEqual(model.activitiesAllowed, true)
        activities.isAllowed = false
        model.publishWidget()
        XCTAssertEqual(model.activitiesAllowed, false)
        model.activities = nil
        XCTAssertNil(model.activitiesAllowed)
    }

    /// What iOS needs to schedule one: the Info.plist key, and the silent alert at the app's root in Linear PCM.
    @MainActor
    func testTheAppDeclaresLiveActivitiesAndBundlesTheSilentAlert() throws {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool, true)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "silence", withExtension: "caf"))
        let file = try AVAudioFile(forReading: url)
        XCTAssertEqual(file.fileFormat.streamDescription.pointee.mFormatID, kAudioFormatLinearPCM)
        XCTAssertEqual(Double(file.length) / file.fileFormat.sampleRate, 0.5, accuracy: 0.01)
        if #available(iOS 26.0, *) { XCTAssertEqual(ActivityKitPrayerScheduler.silentSound, "silence.caf") }
    }
}

/// Records each sync and holds what it is given, as iOS would.
@MainActor
private final class RecordingActivities: PrayerActivityScheduler {
    var isAllowed = true
    private(set) var syncs: [[PrayerActivityItem]] = []
    private(set) var overlaps = 0
    private var running = false

    func sync(_ wanted: [PrayerActivityItem], now: Date) async -> [PrayerActivityItem] {
        if running { overlaps += 1 }
        running = true
        await Task.yield()
        running = false
        syncs.append(wanted)
        return wanted
    }
}
