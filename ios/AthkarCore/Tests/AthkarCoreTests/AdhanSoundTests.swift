import AthkarCore
import Foundation
import Testing

/// «صوت الأذان» (`AdhanSound`): which notification plays the takbeer, and which one the app answers with the whole adhan.
struct AdhanSoundTests {
    private static let prayers: [ReminderRule.PrayerKey] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    private func item(_ target: PlannedNotification.Target, offset: Int = 0,
                      catchUp: Bool = false) -> PlannedNotification {
        PlannedNotification(id: "x", target: target, localDate: "2027-01-10", fireAt: Date(timeIntervalSince1970: 0),
                            offsetMinutes: offset, isCatchUp: catchUp)
    }

    @Test func theDefaultKeepsTheSystemSoundEverywhere() {
        #expect(SettingKey<AdhanSound>.adhanSound.defaultValue == .system)
        for key in Self.prayers {
            #expect(AdhanSound.system.notificationSound(for: item(.prayer(key))) == .standard)
            #expect(!AdhanSound.system.playsFullAdhan(for: item(.prayer(key))))
        }
    }

    /// Both choices play the takbeer at every prayer's adhan, Fajr included; only «الأذان كاملًا» plays the whole
    /// adhan, and never at Fajr, whose recording lacks «الصلاة خير من النوم».
    @Test func atTheAdhanTheTakbeerAndTheWholeAdhanButFajr() {
        for key in Self.prayers {
            let adhan = item(.prayer(key))
            #expect(AdhanSound.takbeer.notificationSound(for: adhan) == .takbeer)
            #expect(AdhanSound.full.notificationSound(for: adhan) == .takbeer)
            #expect(!AdhanSound.takbeer.playsFullAdhan(for: adhan))
            #expect(AdhanSound.full.playsFullAdhan(for: adhan) == (key != .fajr), "\(key)")
        }
    }

    /// A reminder before the adhan, a catch-up planned late, and every other kind keep the system sound.
    @Test func everyOtherNotificationKeepsTheSystemSound() {
        let others = [item(.prayer(.dhuhr), offset: -5), item(.prayer(.asr), offset: -30),
                      item(.prayer(.maghrib), catchUp: true), item(.adhkar(.morning), offset: 60),
                      item(.ramadan(.iftar), offset: -30), item(.exit(.midnight)), item(.exit(.asr), offset: -15)]
        for sound in AdhanSound.allCases {
            for other in others {
                #expect(sound.notificationSound(for: other) == .standard, "\(sound) \(other.target)")
                #expect(!sound.playsFullAdhan(for: other), "\(sound) \(other.target)")
            }
        }
    }

    @Test func storedValuesAreTheSchemaStrings() throws {
        #expect(AdhanSound.allCases.map(\.rawValue) == ["system", "takbeer", "full"])
        let database = try AppDatabase.inMemory()
        #expect(try database.settings.value(for: .adhanSound) == .system)
        try database.settings.set(.full, for: .adhanSound)
        #expect(try database.settings.value(for: .adhanSound) == .full)
    }
}
