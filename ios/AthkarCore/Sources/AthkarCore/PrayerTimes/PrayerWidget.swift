import Foundation

/// What the widgets read (MOBILE_APP_PLAN.md §14, "1.1 widgets"): the five adhan and iqama times of the coming days
/// and each day's sunrise, as the app computed them, the Hijri offset, and today's adhkar progress. It holds no
/// location, history or calculation settings, so the widgets need neither the database nor the calculation.
public struct PrayerWidgetSnapshot: Codable, Equatable, Sendable {
    public struct Prayer: Codable, Equatable, Sendable {
        public let prayer: PrayerTime
        public let adhan: Date
        public let iqama: Date?
        /// The civil day (`YYYY-MM-DD`) whose schedule the time belongs to: an Isha after midnight belongs to the day
        /// before. `nil` in a snapshot an earlier version wrote; the adhan's own day then stands in.
        public let day: String?

        public init(prayer: PrayerTime, adhan: Date, iqama: Date?, day: String? = nil) {
            self.prayer = prayer
            self.adhan = adhan
            self.iqama = iqama
            self.day = day
        }
    }

    /// A widget reads only the format it was built for; any other shows as no snapshot. The fields added since
    /// (`day`, `hijriOffset`, `adhkar`) are optional, so a widget still reads what an earlier version wrote until the
    /// app is opened again.
    public static let currentFormat = 1
    /// Days the app writes, today included; the day before today is written too, for an Isha still within its
    /// window after midnight.
    public static let days = 30
    /// How long a prayer stays on the widget after its adhan, before the next one replaces it.
    public static let currentWindow: TimeInterval = 30 * 60

    public let format: Int
    /// The time zone the times are shown in.
    public let zone: String
    /// The five prayers and sunrise of each day, by time. Sunrise has no iqama.
    public let prayers: [Prayer]
    /// The user's Hijri offset (``CalculationSettings/hijriOffset``), for the date the home widgets show. `nil` in a
    /// snapshot an earlier version wrote: no Hijri date shows until the app is opened.
    public let hijriOffset: Int?
    /// The adhkar as the app last saved them. `nil` in a snapshot an earlier version wrote: no adhkar show.
    public let adhkar: PrayerWidgetAdhkar?

    public init(zone: String, prayers: [Prayer], hijriOffset: Int? = nil, adhkar: PrayerWidgetAdhkar? = nil) {
        format = Self.currentFormat
        self.zone = zone
        self.prayers = prayers.sorted { $0.adhan < $1.adhan }
        self.hijriOffset = hijriOffset
        self.adhkar = adhkar
    }

    /// The prayers of `schedules` with their iqama under `delays`, and each day's sunrise, which ends Fajr's time. A
    /// time a schedule could not compute is left out, and so is a clamped Asr, as in ``NextPrayer``.
    public init(zone: TimeZone, schedules: [PrayerSchedule], delays: IqamaDelays, hijriOffset: Int? = nil,
                adhkar: PrayerWidgetAdhkar? = nil) {
        self.init(zone: zone.identifier, prayers: schedules.flatMap { schedule in
            PrayerTime.allCases.compactMap { prayer in
                guard !(prayer == .asr && schedule.asrClamped), let adhan = schedule[prayer] else { return nil }
                return Prayer(prayer: prayer, adhan: adhan, iqama: delays.iqama(of: prayer, in: schedule),
                              day: schedule.localDate)
            }
        }, hijriOffset: hijriOffset, adhkar: adhkar)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }

    /// `nil` for unreadable data or another format.
    public static func decoded(from data: Data) -> PrayerWidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let snapshot = try? decoder.decode(Self.self, from: data), snapshot.format == currentFormat else {
            return nil
        }
        return snapshot
    }

    /// At `instant`: the prayer whose adhan sounded less than ``currentWindow`` ago, the latest if two did, else the
    /// next adhan or sunrise. Sunrise is never current: once the sun has risen the next prayer shows, from sunrise.
    /// `nil` when the snapshot has no time left.
    public func state(at instant: Date) -> PrayerWidgetState? {
        let latest = prayers.last { $0.adhan <= instant }
        if let current = latest, current.prayer != .sunrise,
           instant < current.adhan.addingTimeInterval(Self.currentWindow) {
            return PrayerWidgetState(phase: .current, prayer: current, start: current.adhan)
        }
        let start = latest.map { $0.prayer == .sunrise ? $0.adhan : $0.adhan.addingTimeInterval(Self.currentWindow) }
        return prayers.first { $0.adhan > instant }.map { PrayerWidgetState(phase: .next, prayer: $0, start: start) }
    }

    /// The widget's timeline from `now`: the state at `now`, then one entry at each instant the state changes, an
    /// adhan or the end of a window, and one at the current prayer's iqama, where the widget stops counting down to
    /// it; up to `limit` entries. When the snapshot runs out, its last entry has no state.
    public func timeline(from now: Date, limit: Int) -> [PrayerWidgetEntry] {
        var entries = [PrayerWidgetEntry(date: now, state: state(at: now))]
        let instants = prayers.flatMap { prayer in
            [prayer.adhan, prayer.adhan.addingTimeInterval(Self.currentWindow)] + [prayer.iqama].compactMap { $0 }
        }
        let changes = Set(instants).filter { $0 > now }.sorted()
        for change in changes {
            guard entries.count < limit, let last = entries.last, last.state != nil else { break }
            let state = state(at: change)
            if state != last.state || (state?.phase == .current && state?.iqama == change) {
                entries.append(PrayerWidgetEntry(date: change, state: state))
            }
        }
        return entries
    }

    /// The civil day at `instant` in the snapshot's zone, as the home widgets and the adhkar ring show it. `nil` when
    /// the snapshot holds no time for that day, or its zone is unknown.
    public func day(at instant: Date) -> PrayerWidgetDay? {
        guard let timeZone = TimeZone(identifier: zone) else { return nil }
        let date = SessionCalendar.localDate(of: instant, in: timeZone)
        let times = prayers.filter { ($0.day ?? SessionCalendar.localDate(of: $0.adhan, in: timeZone)) == date }
        guard !times.isEmpty else { return nil }
        // Evening from the Asr adhan; a day without Asr (clamped at high latitude) turns at Maghrib, and one without
        // either at noon.
        let evening: Bool
        if let turn = times.first(where: { $0.prayer == .asr }) ?? times.first(where: { $0.prayer == .maghrib }) {
            evening = instant >= turn.adhan
        } else {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            evening = calendar.component(.hour, from: instant) >= 12
        }
        return PrayerWidgetDay(date: date, prayers: times, hijriOffset: hijriOffset,
                               period: evening ? .evening : .morning, adhkar: adhkar?.on(date))
    }

    /// The home widgets' and the adhkar ring's timeline from `now`: the state and the day at `now`, then an entry at
    /// each instant either changes: ``timeline(from:limit:)``'s adhans, window ends and iqamas, and each local midnight,
    /// where the day's times, its Hijri date and its adhkar change; up to `limit` entries. When the snapshot runs out,
    /// its last entry has no day.
    public func dayTimeline(from now: Date, limit: Int) -> [PrayerWidgetDayEntry] {
        var entries = [PrayerWidgetDayEntry(date: now, state: state(at: now), day: day(at: now))]
        var instants = Set(prayers.flatMap { prayer in
            [prayer.adhan, prayer.adhan.addingTimeInterval(Self.currentWindow)] + [prayer.iqama].compactMap { $0 }
        })
        if let timeZone = TimeZone(identifier: zone), let last = prayers.last {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            var midnight = calendar.startOfDay(for: now)
            // Through the midnight after the last time, where the snapshot runs out.
            while let next = calendar.date(byAdding: .day, value: 1, to: midnight), midnight <= last.adhan {
                instants.insert(next)
                midnight = next
            }
        }
        for change in instants.filter({ $0 > now }).sorted() {
            guard entries.count < limit, let last = entries.last, last.day != nil else { break }
            let entry = PrayerWidgetDayEntry(date: change, state: state(at: change), day: day(at: change))
            if entry.state != last.state || entry.day != last.day
                || (entry.state?.phase == .current && entry.state?.iqama == change) {
                entries.append(entry)
            }
        }
        return entries
    }
}

/// One day's adhkar for the widgets: each period's adhkar done out of its total, as the الأذكار tab counts them
/// (a period completed by hand counts all of them).
public struct PrayerWidgetAdhkar: Codable, Equatable, Sendable {
    public struct Progress: Codable, Equatable, Sendable {
        public let done: Int
        public let total: Int
        public let complete: Bool

        public init(done: Int, total: Int, complete: Bool) {
            self.done = done
            self.total = total
            self.complete = complete
        }
    }

    /// `YYYY-MM-DD`: the session's day.
    public let date: String
    public let morning: Progress
    public let evening: Progress

    public init(date: String, morning: Progress, evening: Progress) {
        self.date = date
        self.morning = morning
        self.evening = evening
    }

    public subscript(period: Period) -> Progress {
        period == .morning ? morning : evening
    }

    /// The progress on `date`: as saved on the session's day, and none done on another, as a new day starts.
    func on(_ date: String) -> PrayerWidgetAdhkar {
        guard date != self.date else { return self }
        return PrayerWidgetAdhkar(date: date, morning: Progress(done: 0, total: morning.total, complete: false),
                                  evening: Progress(done: 0, total: evening.total, complete: false))
    }
}

/// A civil day as the home widgets and the adhkar ring show it at one instant.
public struct PrayerWidgetDay: Equatable, Sendable {
    /// `YYYY-MM-DD` in the snapshot's zone.
    public let date: String
    /// The day's five prayers and sunrise, by time; fewer when the app could not compute one.
    public let prayers: [PrayerWidgetSnapshot.Prayer]
    /// The user's Hijri offset; `nil` in a snapshot an earlier version wrote.
    public let hijriOffset: Int?
    /// Morning until the day's Asr adhan, evening from it.
    public let period: Period
    /// The day's adhkar; `nil` in a snapshot an earlier version wrote.
    public let adhkar: PrayerWidgetAdhkar?

    public init(date: String, prayers: [PrayerWidgetSnapshot.Prayer], hijriOffset: Int?, period: Period,
                adhkar: PrayerWidgetAdhkar?) {
        self.date = date
        self.prayers = prayers
        self.hijriOffset = hijriOffset
        self.period = period
        self.adhkar = adhkar
    }
}

/// A day timeline entry: from `date`, the widget shows `state` and `day`, or asks for the app to be opened when there
/// is no day.
public struct PrayerWidgetDayEntry: Equatable, Sendable {
    public let date: Date
    public let state: PrayerWidgetState?
    public let day: PrayerWidgetDay?

    public init(date: Date, state: PrayerWidgetState?, day: PrayerWidgetDay?) {
        self.date = date
        self.state = state
        self.day = day
    }
}

/// One prayer, or sunrise, as the widget shows it.
public struct PrayerWidgetState: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable {
        /// Its adhan sounded less than ``PrayerWidgetSnapshot/currentWindow`` ago.
        case current
        /// The next adhan.
        case next
    }

    public let phase: Phase
    public let prayer: PrayerTime
    public let adhan: Date
    public let iqama: Date?
    /// When the widget began showing this: the adhan of a current prayer, and for the next one the end of the window
    /// before it. `nil` when the snapshot holds no earlier prayer. The widget's ring drains from it.
    public let start: Date?

    public init(phase: Phase, prayer: PrayerTime, adhan: Date, iqama: Date?, start: Date? = nil) {
        self.phase = phase
        self.prayer = prayer
        self.adhan = adhan
        self.iqama = iqama
        self.start = start
    }

    init(phase: Phase, prayer: PrayerWidgetSnapshot.Prayer, start: Date?) {
        self.init(phase: phase, prayer: prayer.prayer, adhan: prayer.adhan, iqama: prayer.iqama, start: start)
    }
}

/// A timeline entry: from `date`, the widget shows `state`, or asks for the app to be opened when it is `nil`.
public struct PrayerWidgetEntry: Equatable, Sendable {
    public let date: Date
    public let state: PrayerWidgetState?

    public init(date: Date, state: PrayerWidgetState?) {
        self.date = date
        self.state = state
    }
}
