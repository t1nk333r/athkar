import AthkarCore
import AVFoundation
import Foundation
import UserNotifications
import XCTest
@testable import Athkar

/// The UserNotifications adapter alone: the requests iOS receives for `ReminderModel`'s plan, and what the model reads
/// back. Replan ordering runs on the same model in the portable `ReminderReplanTests`.
final class ReminderNotificationsTests: XCTestCase {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!
    /// 2100-01-01 03:50 in Riyadh: Fajr's reminder, 10 minutes before the adhan.
    private let fajrReminder = Date(timeIntervalSince1970: 4_102_447_800)

    private func fajrRequest() -> ReminderRequest {
        let item = PlannedNotification(id: "prayer.fajr.2100-01-01", target: .prayer(.fajr), localDate: "2100-01-01",
                                       fireAt: fajrReminder, offsetMinutes: -10, isCatchUp: false)
        return ReminderRequest(item: item, ruleId: "prayer_fajr", now: fajrReminder.addingTimeInterval(-86_400),
                               zone: zone)
    }

    @MainActor
    func testCalendarRequestKeepsItsIDContentAndWallClock() throws {
        let request = UserNotificationCenterAdapter.request(fajrRequest())

        XCTAssertEqual(request.identifier, "prayer.fajr.2100-01-01")
        XCTAssertEqual(request.content.title, "صلاة الفجر")
        XCTAssertEqual(request.content.body, "بقي ١٠ دقائق على أذان الفجر.")
        XCTAssertEqual(request.content.threadIdentifier, "prayer")
        XCTAssertEqual(request.content.userInfo[ReminderModel.ruleIdKey] as? String, "prayer_fajr")
        XCTAssertEqual(request.content.userInfo[ReminderModel.targetKey] as? String, "prayer.fajr.2100-01-01")
        XCTAssertNotNil(request.content.sound)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        let components = trigger.dateComponents
        XCTAssertEqual(components.timeZone, zone)
        XCTAssertEqual([components.year, components.month, components.day, components.hour, components.minute,
                        components.second], [2100, 1, 1, 3, 50, 0])
        XCTAssertEqual(trigger.nextTriggerDate(), fajrReminder)
    }

    @MainActor
    func testCatchUpRequestFiresOneSecondAfterPlanning() throws {
        let now = Date(timeIntervalSince1970: 4_102_444_800)
        // The planner's catch-up instant, and one already past by the time the request is built.
        for fireAt in [now.addingTimeInterval(1), now.addingTimeInterval(-30)] {
            let item = PlannedNotification(id: "adhkar.morning.2100-01-01", target: .adhkar(.morning),
                                           localDate: "2100-01-01", fireAt: fireAt, offsetMinutes: 60, isCatchUp: true)
            let request = UserNotificationCenterAdapter.request(
                ReminderRequest(item: item, ruleId: "adhkar_morning", now: now, zone: zone))

            let trigger = try XCTUnwrap(request.trigger as? UNTimeIntervalNotificationTrigger)
            XCTAssertEqual(trigger.timeInterval, 1)
            XCTAssertFalse(trigger.repeats)
            XCTAssertEqual(request.identifier, "adhkar.morning.2100-01-01")
            XCTAssertEqual(request.content.title, "أذكار الصباح")
            XCTAssertEqual(request.content.body, "مرّت ساعة على صلاة الفجر. حان وقت أذكار الصباح.")
            XCTAssertEqual(request.content.threadIdentifier, "adhkar")
            XCTAssertEqual(request.content.userInfo[ReminderModel.ruleIdKey] as? String, "adhkar_morning")
        }
    }

    /// «صوت الأذان»: the reminder at the adhan carries the whole adhan's flag only with «الأذان كاملًا» and not at Fajr;
    /// a reminder before the adhan never does. The sounds are in the app bundle: the takbeer, the alarms' copy of it
    /// and the pre-adhan chime at its root.
    @MainActor
    func testTheAdhanFlagAndTheBundledSounds() throws {
        func content(_ key: ReminderRule.PrayerKey, offset: Int, _ sound: AdhanSound) -> UNNotificationContent {
            let item = PlannedNotification(id: "prayer.\(key.rawValue).2100-01-01", target: .prayer(key),
                                           localDate: "2100-01-01", fireAt: fajrReminder, offsetMinutes: offset,
                                           isCatchUp: false)
            return UserNotificationCenterAdapter.request(
                ReminderRequest(item: item, ruleId: ReminderRule.prayerId(key),
                                now: fajrReminder.addingTimeInterval(-86_400), zone: zone, adhanSound: sound)).content
        }
        func flag(_ content: UNNotificationContent) -> Bool { ReminderPayload(content.userInfo).playsAdhan }

        XCTAssertTrue(flag(content(.isha, offset: 0, .full)))
        XCTAssertFalse(flag(content(.fajr, offset: 0, .full)))
        XCTAssertFalse(flag(content(.isha, offset: -5, .full)))
        XCTAssertFalse(flag(content(.isha, offset: 0, .takbeer)))
        XCTAssertFalse(flag(content(.isha, offset: 0, .system)))
        XCTAssertNil(content(.isha, offset: 0, .takbeer).userInfo[ReminderModel.adhanKey])
        for sound in AdhanSound.allCases {
            XCTAssertNotNil(content(.fajr, offset: 0, sound).sound)
        }
        XCTAssertNotNil(Bundle.main.url(forResource: "adhan-takbeer", withExtension: "caf"))
        XCTAssertNotNil(Bundle.main.url(forResource: "adhan-takbeer-alarm", withExtension: "caf"))
        XCTAssertNotNil(Bundle.main.url(forResource: "pre-adhan-chime", withExtension: "caf"))
        XCTAssertNotNil(Bundle.main.url(forResource: "adhan-full", withExtension: "m4a"))
    }

    /// On screen, a reminder sounds unless it asks for the whole adhan and the adhan plays instead.
    func testAReminderOnScreenIsSilentOnlyWhileTheWholeAdhanPlays() {
        let adhan = ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2100-01-01", playsAdhan: true)
        let other = ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2100-01-01")
        XCTAssertEqual(ReminderNotificationDelegate.presentationOptions(for: adhan, playsAdhan: true), [.banner, .list])
        XCTAssertEqual(ReminderNotificationDelegate.presentationOptions(for: adhan, playsAdhan: false),
                       [.banner, .list, .sound])
        XCTAssertEqual(ReminderNotificationDelegate.presentationOptions(for: other, playsAdhan: true),
                       [.banner, .list, .sound])
    }

    @MainActor
    func testPendingRequestReadsItsTitleAndNextFireDate() {
        let pending = UserNotificationCenterAdapter.pending(UserNotificationCenterAdapter.request(fajrRequest()))
        XCTAssertEqual(pending,
                       PendingReminder(id: "prayer.fajr.2100-01-01", title: "صلاة الفجر", fireAt: fajrReminder))
    }

    /// «إعادة التذكير»: a follow-up is Time Sensitive and says the period is not complete; the first stays active.
    @MainActor
    func testAFollowUpIsTimeSensitive() {
        let fireAt = Date(timeIntervalSince1970: 4_102_455_000)
        let first = PlannedNotification(id: "adhkar.evening.2100-01-01", target: .adhkar(.evening),
                                        localDate: "2100-01-01", fireAt: fireAt, offsetMinutes: 60, isCatchUp: false)
        let followUp = PlannedNotification(id: "adhkar.evening.2100-01-01.2", target: .adhkar(.evening),
                                           localDate: "2100-01-01", fireAt: fireAt.addingTimeInterval(3600),
                                           offsetMinutes: 120, isCatchUp: false, followUp: 2)
        let firstContent = ReminderModel.content(first, ruleId: "adhkar_evening")
        XCTAssertEqual(firstContent.interruptionLevel, .active)
        XCTAssertEqual(firstContent.body, "مرّت ساعة على صلاة العصر. حان وقت أذكار المساء.")
        let content = ReminderModel.content(followUp, ruleId: "adhkar_evening")
        XCTAssertEqual(content.interruptionLevel, .timeSensitive)
        XCTAssertEqual(content.title, "أذكار المساء")
        XCTAssertEqual(content.body, "لم تُكمل أذكار المساء بعد.")
        XCTAssertEqual(content.threadIdentifier, "adhkar")
        XCTAssertEqual(content.userInfo[ReminderModel.targetKey] as? String, "adhkar.evening.2100-01-01.2")
        // A tapped follow-up opens its deck, as the first does.
        XCTAssertEqual(ReminderPayload(content.userInfo).deck, .evening)
    }

    /// An alarm's ID follows its request ID and fire time: the same plan keeps it, a moved time replaces it.
    @MainActor
    func testAnAlarmIDFollowsItsRequestAndTime() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("AlarmKit needs iOS 26") }
        let fireAt = Date(timeIntervalSince1970: 4_102_455_000)
        func item(_ id: String, _ at: Date) -> PlannedNotification {
            PlannedNotification(id: id, target: .adhkar(.morning), localDate: "2100-01-01", fireAt: at,
                                offsetMinutes: 90, isCatchUp: false, followUp: 1)
        }
        let id = AlarmKitReminderScheduler.alarmID(item("adhkar.morning.2100-01-01.1", fireAt))
        XCTAssertEqual(id, AlarmKitReminderScheduler.alarmID(item("adhkar.morning.2100-01-01.1", fireAt)))
        XCTAssertNotEqual(id, AlarmKitReminderScheduler.alarmID(item("adhkar.morning.2100-01-01.2", fireAt)))
        XCTAssertNotEqual(id, AlarmKitReminderScheduler.alarmID(item("adhkar.morning.2100-01-01.1",
                                                                 fireAt.addingTimeInterval(60))))
    }

    /// A prayer's reminder is Time Sensitive, before the adhan or at it, a catch-up too; an exit reminder stays active.
    @MainActor
    func testAPrayerReminderIsTimeSensitive() {
        XCTAssertEqual(UserNotificationCenterAdapter.request(fajrRequest()).content.interruptionLevel, .timeSensitive)
        for (offset, catchUp) in [(0, false), (0, true)] {
            let item = PlannedNotification(id: "prayer.isha.2100-01-01", target: .prayer(.isha),
                                           localDate: "2100-01-01", fireAt: fajrReminder, offsetMinutes: offset,
                                           isCatchUp: catchUp)
            XCTAssertEqual(ReminderModel.content(item, ruleId: "prayer_isha").interruptionLevel, .timeSensitive)
        }
        let exit = PlannedNotification(id: "exit.midnight.2100-01-01", target: .exit(.midnight),
                                       localDate: "2100-01-01", fireAt: fajrReminder, offsetMinutes: -30,
                                       isCatchUp: false)
        XCTAssertEqual(ReminderModel.content(exit, ruleId: "exit_midnight").interruptionLevel, .active)
    }

    /// A prayer's alarm at its adhan changes ID with «صوت الأذان»'s part in it, so a replan replaces it with one that
    /// rings the new sound; one before the adhan has an ID of its own because it rings the chime (not 1.25's system
    /// alarm) and ignores «صوت الأذان»; a catch-up and a follow-up keep the plain ID.
    @MainActor
    func testAPrayerAlarmIDFollowsTheAdhanSound() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("AlarmKit needs iOS 26") }
        func item(_ offset: Int, catchUp: Bool = false) -> PlannedNotification {
            PlannedNotification(id: "prayer.dhuhr.2100-01-01", target: .prayer(.dhuhr), localDate: "2100-01-01",
                                fireAt: fajrReminder, offsetMinutes: offset, isCatchUp: catchUp)
        }
        let ids = AdhanSound.allCases.map { AlarmKitReminderScheduler.alarmID(item(0), adhanSound: $0) }
        XCTAssertEqual(Set(ids).count, 3)
        XCTAssertEqual(ids[0], AlarmKitReminderScheduler.alarmID(item(0)))
        let before = AdhanSound.allCases.map { AlarmKitReminderScheduler.alarmID(item(-10), adhanSound: $0) }
        XCTAssertEqual(Set(before).count, 1)
        XCTAssertNotEqual(before[0], ids[0], "the chime's alarm has an ID of its own")
        XCTAssertEqual(AlarmKitReminderScheduler.alarmID(item(-10, catchUp: true)), ids[0])
        let followUp = PlannedNotification(id: "adhkar.morning.2100-01-01.1", target: .adhkar(.morning),
                                           localDate: "2100-01-01", fireAt: fajrReminder, offsetMinutes: 90,
                                           isCatchUp: false, followUp: 1)
        XCTAssertEqual(AlarmKitReminderScheduler.alarmID(followUp, adhanSound: .full),
                       AlarmKitReminderScheduler.alarmID(followUp))
    }

    /// «منبّه» with «التكبير» or «الأذان كاملًا» at the adhan: the alarm rings the alarm's own copy of the takbeer
    /// (`adhan-takbeer-alarm.caf`), not the notification's file. It is bundled at the app's root as Linear PCM,
    /// 16-bit, mono, 48 kHz, 27 s: the format AlarmKit's alert sound plays.
    @MainActor
    func testAPrayerAlarmsTakbeerIsTheAlarmsOwnPCMCopy() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("AlarmKit needs iOS 26") }
        XCTAssertEqual(AlarmKitReminderScheduler.takbeerAlarmSound, "adhan-takbeer-alarm.caf")
        XCTAssertNotEqual(AlarmKitReminderScheduler.takbeerAlarmSound, ReminderModel.takbeerSound.rawValue)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "adhan-takbeer-alarm", withExtension: "caf"))
        let file = try AVAudioFile(forReading: url)
        let format = file.fileFormat
        XCTAssertEqual(format.commonFormat, .pcmFormatInt16)
        XCTAssertEqual(format.sampleRate, 48_000)
        XCTAssertEqual(format.channelCount, 1)
        XCTAssertEqual(format.streamDescription.pointee.mBitsPerChannel, 16)
        XCTAssertEqual(Double(file.length) / format.sampleRate, 27.0, accuracy: 0.01)
    }

    /// «قبل الأذان بـ…»'s alarm rings the gentle chime (`pre-adhan-chime.caf`), bundled at the app's root as Linear
    /// PCM, 16-bit, mono, 48 kHz, 10 s: the format AlarmKit's alert sound plays, under its 30 s limit.
    @MainActor
    func testThePreAdhanChimeIsBundledAsAlarmPCM() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("AlarmKit needs iOS 26") }
        XCTAssertEqual(AlarmKitReminderScheduler.preAdhanAlarmSound, "pre-adhan-chime.caf")
        XCTAssertNotEqual(AlarmKitReminderScheduler.preAdhanAlarmSound, AlarmKitReminderScheduler.takbeerAlarmSound)
        XCTAssertNotEqual(AlarmKitReminderScheduler.preAdhanAlarmSound, ReminderModel.takbeerSound.rawValue)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "pre-adhan-chime", withExtension: "caf"))
        let file = try AVAudioFile(forReading: url)
        let format = file.fileFormat
        XCTAssertEqual(format.commonFormat, .pcmFormatInt16)
        XCTAssertEqual(format.sampleRate, 48_000)
        XCTAssertEqual(format.channelCount, 1)
        XCTAssertEqual(format.streamDescription.pointee.mBitsPerChannel, 16)
        let seconds = Double(file.length) / format.sampleRate
        XCTAssertEqual(seconds, 10.0, accuracy: 0.01)
        XCTAssertLessThan(seconds, 30, "AlarmKit's alert sound limit")
    }

    /// «منبّه» and «صوت الأذان»: a prayer's alarm at the adhan («عند الأذان») rings the takbeer with «التكبير» or
    /// «الأذان كاملًا» and the system's alarm sound with «الافتراضي»; a reminder before the adhan («قبل الأذان بـ…»)
    /// rings the gentle chime whatever «صوت الأذان» says, never the takbeer, and its second button is «أوقات الصلاة»,
    /// not «الأذان كاملًا»; a catch-up keeps the system's alarm sound.
    @MainActor
    func testEachPrayerAlarmRingsItsSound() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("AlarmKit needs iOS 26") }
        func item(_ offset: Int, prayer: ReminderRule.PrayerKey = .fajr, catchUp: Bool = false) -> PlannedNotification {
            PlannedNotification(id: "prayer.\(prayer.rawValue).2100-01-01", target: .prayer(prayer),
                                localDate: "2100-01-01", fireAt: fajrReminder, offsetMinutes: offset, isCatchUp: catchUp)
        }
        let soundName = AlarmKitReminderScheduler.prayerAlarmSoundName
        let chime = AlarmKitReminderScheduler.preAdhanAlarmSound
        let takbeer = AlarmKitReminderScheduler.takbeerAlarmSound
        XCTAssertNil(soundName(item(0), .system))
        XCTAssertEqual(soundName(item(0), .takbeer), takbeer)
        XCTAssertEqual(soundName(item(0), .full), takbeer)
        XCTAssertNil(soundName(item(0, catchUp: true), .takbeer))
        XCTAssertNil(soundName(item(0, catchUp: true), .full))
        for offset in [-5, -10, -15, -30] {
            for sound in AdhanSound.allCases {
                XCTAssertEqual(soundName(item(offset), sound), chime, "\(offset) \(sound)")
                XCTAssertEqual(sound.notificationSound(for: item(offset)), .standard, "\(offset) \(sound)")
                XCTAssertFalse(sound.playsFullAdhan(for: item(offset)), "\(offset) \(sound)")
            }
            for sound in AdhanSound.allCases {
                XCTAssertNil(soundName(item(offset, catchUp: true), sound), "\(offset) caught up \(sound)")
            }
        }
        XCTAssertTrue(AdhanSound.full.playsFullAdhan(for: item(0, prayer: .dhuhr)), "the adhan keeps «الأذان كاملًا»")
        XCTAssertFalse(AdhanSound.full.playsFullAdhan(for: item(0, prayer: .fajr)), "never at Fajr")
    }

    @MainActor
    func testAuthorizationStatusesMapToTheModelsThreeStates() {
        XCTAssertEqual(UserNotificationCenterAdapter.authorization(.notDetermined), .notDetermined)
        XCTAssertEqual(UserNotificationCenterAdapter.authorization(.denied), .denied)
        for status in [UNAuthorizationStatus.authorized, .provisional, .ephemeral] {
            XCTAssertEqual(UserNotificationCenterAdapter.authorization(status), .allowed)
        }
    }
}
