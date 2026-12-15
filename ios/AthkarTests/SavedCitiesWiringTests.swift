import AthkarCore
import Foundation
import XCTest
@testable import Athkar

/// The actual `AppModel` with several saved cities: the prayer times, the lock-screen widget and the reminder inputs
/// follow the active city when it is chosen, added or deleted.
final class SavedCitiesWiringTests: XCTestCase {
    @MainActor
    func testTheWidgetAndTheRemindersFollowTheActiveCity() throws {
        let support = try NativeTestSupport()
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                           source: .manual, updatedAt: nil))
        try support.database.location.save(LocationProfile(label: "نيويورك", latitude: 40.71, longitude: -74.01,
                                                           zoneId: "America/New_York", source: .list, updatedAt: nil))
        let widget = RecordingPrayerWidget()
        let app = try support.makeAppModel(widget: widget)
        XCTAssertEqual(app.prayer.cities.map(\.latitude), [24.71, 40.71])
        XCTAssertEqual(app.prayer.location?.label, "نيويورك", "the last city saved is active")
        XCTAssertEqual(app.prayer.zone.identifier, "America/New_York")
        XCTAssertEqual((widget.published.last ?? nil)?.zone, "America/New_York")
        XCTAssertEqual(app.reminders.inputs(noon)?.zone.identifier, "America/New_York")
        let newYork = try XCTUnwrap(app.prayer.schedule(on: support.today)?.fajr)

        app.prayer.activate(app.prayer.cities[0])
        XCTAssertEqual(app.prayer.location?.latitude, 24.71)
        XCTAssertEqual(app.prayer.cities.map(\.active), [true, false])
        XCTAssertEqual((widget.published.last ?? nil)?.zone, "Asia/Riyadh")
        let inputs = try XCTUnwrap(app.reminders.inputs(noon))
        XCTAssertEqual(inputs.zone.identifier, "Asia/Riyadh")
        let riyadh = try XCTUnwrap(inputs.schedule(support.today)?.fajr)
        XCTAssertNotEqual(riyadh, newYork)
        XCTAssertEqual(app.prayer.schedule(on: support.today)?.fajr, riyadh)

        // A city from the list is added beside the others and becomes active.
        app.prayer.setManualLocation(latitude: 21.54, longitude: 39.17, label: "جدة، السعودية")
        XCTAssertEqual(app.prayer.cities.count, 3)
        XCTAssertEqual(app.prayer.location?.source, .list)
        XCTAssertEqual(app.prayer.location?.label, "جدة، السعودية")

        // Deleting the active city activates the first one left; deleting every city leaves no times.
        app.prayer.delete(try XCTUnwrap(app.prayer.location))
        XCTAssertEqual(app.prayer.location?.latitude, 24.71)
        XCTAssertEqual((widget.published.last ?? nil)?.zone, "Asia/Riyadh")
        for city in app.prayer.cities { app.prayer.delete(city) }
        XCTAssertNil(app.prayer.location)
        XCTAssertEqual(app.prayer.cities, [])
        XCTAssertEqual(widget.published.last, .some(nil), "no city, no times for the widget")
        XCTAssertNil(app.reminders.inputs(noon)?.schedule(support.today))
        XCTAssertNil(app.failure)
    }

    /// A backup import with several cities reaches the model on reload, with the file's active city.
    @MainActor
    func testReloadReadsTheImportedCities() throws {
        let support = try NativeTestSupport()
        let app = try support.makeAppModel()
        XCTAssertNil(app.prayer.location)
        try support.database.location.save(LocationProfile(latitude: 21.42, longitude: 39.83, source: .imported,
                                                           updatedAt: nil))
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, source: .imported,
                                                           updatedAt: nil))
        app.prayer.reload()
        XCTAssertEqual(app.prayer.cities.count, 2)
        XCTAssertEqual(app.prayer.location?.latitude, 24.71)
    }
}

/// What the actual `AppModel` publishes for the widgets besides the times: the Hijri offset and today's adhkar, each
/// period's done out of its total (MOBILE_APP_PLAN.md §14).
final class WidgetSnapshotWiringTests: XCTestCase {
    @MainActor
    func testTheWidgetsGetTheHijriOffsetAndTodaysAdhkar() throws {
        let support = try NativeTestSupport()
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                           source: .manual, updatedAt: nil))
        let widget = RecordingPrayerWidget()
        let app = try support.makeAppModel(widget: widget)
        let morning = app.adhkar.summary(.morning).total
        let evening = app.adhkar.summary(.evening).total
        XCTAssertGreaterThan(morning, 0)
        XCTAssertGreaterThan(evening, 0)
        let first = try XCTUnwrap(widget.published.last ?? nil, "the first snapshot is published at launch")
        XCTAssertEqual(first.hijriOffset, 0)
        XCTAssertEqual(first.adhkar, PrayerWidgetAdhkar(
            date: support.today, morning: .init(done: 0, total: morning, complete: false),
            evening: .init(done: 0, total: evening, complete: false)))

        app.prayer.setHijriOffset(1)
        XCTAssertEqual((widget.published.last ?? nil)?.hijriOffset, 1)

        // One evening adhkar counted to its target, and the morning completed by hand, which counts all of it.
        let target = try XCTUnwrap(app.adhkar.cards.evening.first?.target)
        for _ in 0..<target { _ = app.adhkar.tap(.evening, at: 0) }
        XCTAssertTrue(app.adhkar.setManualCompletion(.morning, completed: true))
        let progress = PrayerWidgetAdhkar(
            date: support.today, morning: .init(done: morning, total: morning, complete: true),
            evening: .init(done: 1, total: evening, complete: false))
        XCTAssertEqual(app.adhkar.widgetProgress, progress)
        app.prayer.publishWidget()
        XCTAssertEqual((widget.published.last ?? nil)?.adhkar, progress)
        XCTAssertEqual((widget.published.last ?? nil)?.hijriOffset, 1)
        XCTAssertNil(app.failure)
    }
}

/// 2026-10-14 at 12:00 UTC.
private let noon = Date(timeIntervalSince1970: 1_791_979_200)
