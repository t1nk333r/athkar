import AthkarCore
import SwiftUI
import WidgetKit

/// The widgets (MOBILE_APP_PLAN.md §14, "1.1 widgets"): the prayer on the Lock Screen and in a small Home Screen
/// widget, the day in a medium one, and the adhkar ring on the Lock Screen. All read the app's snapshot
/// (``PrayerWidgetStore``); without it they ask for the app to be opened. «عدّاد الصلاة», the Live Activity, carries its
/// own times.
@main
struct AthkarWidgets: WidgetBundle {
    var body: some Widget {
        PrayerWidget()
        DayWidget()
        AdhkarWidget()
        PrayerActivityWidget()
    }
}

/// The prayer whose adhan sounded within the last half hour, then the next prayer (``PrayerWidgetSnapshot``), with a
/// live countdown to the next adhan, or to the current prayer's iqama until it is due. The times are the app's
/// (``PrayerWidgetStore``); without them the widget asks for the app to be opened.
struct PrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "prayer", provider: PrayerTimelineProvider()) { entry in
            PrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("الصلاة")
        .description("تعرض الصلاة القادمة والوقت الباقي على أذانها، ثم الصلاة الحالية والوقت الباقي على إقامتها.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular, .systemSmall])
    }
}

/// The day on the Home Screen: the Hijri date, the countdown, the day's six times with the current or next prayer
/// marked, and the morning and evening adhkar, each opening its deck.
struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: DayTimelineProvider()) { entry in
            DayWidgetView(entry: entry)
        }
        .configurationDisplayName("اليوم")
        .description("مواقيت اليوم والصلاة القادمة، والتاريخ الهجري، وأذكار الصباح والمساء.")
        .supportedFamilies([.systemMedium])
    }
}

/// The adhkar ring on the Lock Screen: the morning adhkar until Asr, then the evening adhkar, done out of all.
struct AdhkarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "adhkar", provider: DayTimelineProvider()) { entry in
            AdhkarRingView(entry: entry)
        }
        .configurationDisplayName("الأذكار")
        .description("تقدّمك في أذكار الصباح حتى العصر، ثم في أذكار المساء.")
        .supportedFamilies([.accessoryCircular])
    }
}

/// Ends the prayer Live Activities that are finished when a widget reads its timeline. iOS has no scheduled end, so
/// without this, or the app opened, a finished one would stay on the Lock Screen for hours.
enum FinishedActivities {
    /// `date`, or the next activity's end if it comes first, so a timeline is read again then.
    static func nextRead(_ date: Date, now: Date) -> Date {
        let ends = PrayerActivities.held().map(\.item.end).filter { $0 > now }
        // A second on, so that the activity is finished by then.
        return ends.min().map { min($0.addingTimeInterval(1), date) } ?? date
    }

    /// Hands `timeline` to WidgetKit, at once when no activity is finished; otherwise after they end, since iOS may
    /// suspend the extension once it has the timeline.
    static func reply<Entry: TimelineEntry & Sendable>(_ timeline: Timeline<Entry>, at now: Date,
                                                       to completion: @escaping (Timeline<Entry>) -> Void) {
        let finished = PrayerActivities.held().filter { $0.item.end <= now }.map(\.id)
        guard !finished.isEmpty else { return completion(timeline) }
        let pending = Pending(timeline: timeline, completion: completion)
        Task {
            await PrayerActivities.end(finished)
            pending.completion(pending.timeline)
        }
    }

    /// WidgetKit takes the completion on any thread, once.
    private struct Pending<Entry: TimelineEntry & Sendable>: @unchecked Sendable {
        let timeline: Timeline<Entry>
        let completion: (Timeline<Entry>) -> Void
    }
}

// MARK: - The prayer

struct PrayerTimelineEntry: TimelineEntry {
    let date: Date
    let state: PrayerWidgetState?
    let zone: TimeZone
}

struct PrayerTimelineProvider: TimelineProvider {
    /// Entries in one timeline: about two days of prayers, each with its adhan, iqama and the end of its window.
    static let entryLimit = 32

    func placeholder(in context: Context) -> PrayerTimelineEntry {
        Self.sample
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerTimelineEntry) -> Void) {
        let entry = Self.entries(from: Date(), limit: 1)[0]
        completion(context.isPreview && entry.state == nil ? Self.sample : entry)
    }

    /// Read again after the last change it holds, and at least an hour on; within 15 minutes when it has no times,
    /// which the app may have written since or the locked phone may not have let it read.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerTimelineEntry>) -> Void) {
        let now = Date()
        let entries = Self.entries(from: now, limit: Self.entryLimit)
        let last = entries.last?.date ?? now
        let soonest = now.addingTimeInterval(entries.count == 1 && entries[0].state == nil ? 15 * 60 : 60 * 60)
        let next = FinishedActivities.nextRead(max(last, soonest), now: now)
        FinishedActivities.reply(Timeline(entries: entries, policy: .after(next)), at: now, to: completion)
    }

    /// At least one entry.
    private static func entries(from now: Date, limit: Int) -> [PrayerTimelineEntry] {
        guard let snapshot = PrayerWidgetStore.load() else {
            return [PrayerTimelineEntry(date: now, state: nil, zone: .current)]
        }
        let zone = TimeZone(identifier: snapshot.zone) ?? .current
        return snapshot.timeline(from: now, limit: limit).map {
            PrayerTimelineEntry(date: $0.date, state: $0.state, zone: zone)
        }
    }

    /// The widget gallery's example: Asr's adhan ten minutes ago.
    private static var sample: PrayerTimelineEntry {
        let now = Date()
        return PrayerTimelineEntry(date: now, state: PrayerWidgetState(
            phase: .current, prayer: .asr, adhan: now.addingTimeInterval(-10 * 60),
            iqama: now.addingTimeInterval(10 * 60), start: now.addingTimeInterval(-10 * 60)), zone: .current)
    }
}

struct PrayerWidgetView: View {
    let entry: PrayerTimelineEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar-EG"))
            .containerBackground(for: .widget) {
                if family == .systemSmall {
                    WidgetColors(colorScheme).paper
                } else if family == .accessoryCircular && countdown == nil {
                    // The countdown's ring has a track of its own.
                    AccessoryWidgetBackground()
                }
            }
            // The المواقيت tab (spec/routes.md).
            .widgetURL(URL(string: "athkar://prayers"))
    }

    private var countdown: Countdown? { Countdown(entry.state, at: entry.date) }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryCircular: circular
        case .systemSmall: small
        default: rectangular
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let state = entry.state {
                Text(Self.caption(state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(Self.name(state.prayer)) \(time(state.adhan))")
                    .font(.headline)
                    .widgetAccentable()
                if let countdown {
                    Text("\(countdown.event == .iqama ? "الإقامة " : "")بعد \(countdown.timer)")
                        .monospacedDigit()
                } else if let iqama = state.iqama {
                    Text("الإقامة \(time(iqama))")
                }
            } else {
                Text("مواقيت الصلاة")
                    .font(.headline)
                    .widgetAccentable()
                Text("افتح التطبيق وحدّد موقعك لعرضها.")
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// The Home Screen's small widget: the Lock Screen's prayer and countdown, larger, with a bar that drains to the
    /// adhan or iqama.
    private var small: some View {
        let colors = WidgetColors(colorScheme)
        return VStack(alignment: .leading, spacing: 2) {
            if let state = entry.state {
                Text(Self.caption(state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Self.name(state.prayer))
                    .font(.title.bold())
                    .widgetAccentable()
                Text(state.iqama.map { "\(time(state.adhan)) · الإقامة \(time($0))" } ?? time(state.adhan))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let countdown {
                    Text("\(countdown.event == .iqama ? "الإقامة " : "")بعد \(countdown.timer)")
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(colors.accent)
                        .widgetAccentable()
                    ProgressView(timerInterval: countdown.interval, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.linear)
                    .tint(colors.accent)
                    .widgetAccentable()
                }
            } else {
                Text("مواقيت الصلاة")
                    .font(.headline)
                    .widgetAccentable()
                Text("افتح التطبيق وحدّد موقعك لعرضها.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private var inline: some View {
        Group {
            if let state = entry.state {
                if let countdown {
                    // «العصر بعد ١:٢٣:٤٥», «إقامة العصر بعد ٩:٥٩».
                    Text("\(Self.title(countdown, state.prayer)) بعد \(countdown.timer)")
                        .monospacedDigit()
                } else {
                    Text("\(Self.name(state.prayer)) الآن")
                }
            } else {
                Text("افتح التطبيق لعرض المواقيت")
            }
        }
    }

    private var circular: some View {
        Group {
            if let state = entry.state, let countdown {
                // A ring that drains to the adhan or iqama, around the prayer and the time left.
                ProgressView(timerInterval: countdown.interval, countsDown: true) {
                    Text(Self.title(countdown, state.prayer))
                } currentValueLabel: {
                    VStack(spacing: 0) {
                        Text(countdown.event == .iqama ? "الإقامة" : Self.name(state.prayer))
                            .font(.caption2)
                        countdown.timer
                            .font(.caption.bold())
                            .monospacedDigit()
                    }
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                }
                .progressViewStyle(.circular)
                .widgetAccentable()
            } else if let state = entry.state {
                VStack(spacing: 0) {
                    Text("الآن")
                        .font(.caption2)
                    Text(Self.name(state.prayer))
                        .font(.caption.bold())
                        .widgetAccentable()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(2)
            } else {
                Image(systemName: "moon.stars")
                    .font(.title3)
            }
        }
    }

    /// As the app writes it: «٥:٠٣ م» (ArabicFormat.time).
    private func time(_ instant: Date) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).hour().minute()
        style.timeZone = entry.zone
        return instant.formatted(style)
    }

    /// Sunrise is not a prayer: «الوقت القادم» over «الشروق ٥:٣٠ ص».
    static func caption(_ state: PrayerWidgetState) -> String {
        state.phase == .current ? "الصلاة الحالية" : state.prayer == .sunrise ? "الوقت القادم" : "الصلاة القادمة"
    }

    /// «العصر» before its adhan, «إقامة العصر» before its iqama.
    static func title(_ countdown: Countdown, _ prayer: PrayerTime) -> String {
        switch countdown.event {
        case .adhan: name(prayer)
        case .iqama: "إقامة \(name(prayer))"
        }
    }

    /// The app's names (PrayerNames.name).
    nonisolated static func name(_ prayer: PrayerTime) -> String {
        switch prayer {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }
}

/// An adhan or iqama a widget counts down to, from when it began showing its prayer.
struct Countdown {
    let event: PrayerCountdown.Event
    let interval: ClosedRange<Date>

    /// What `state` counts down to at `now`, as the app's counters do (``PrayerCountdown``): the next adhan, or the
    /// current prayer's iqama until it is due. `nil` once the iqama is due, for a current prayer without one, and
    /// without a state. The interval runs from when the widget began showing the prayer, which a ring drains from.
    init?(_ state: PrayerWidgetState?, at now: Date) {
        guard let state else { return nil }
        switch state.phase {
        case .next:
            self.init(event: .adhan, from: state.start, now: now, to: state.adhan)
        case .current:
            guard let iqama = state.iqama, iqama > now else { return nil }
            self.init(event: .iqama, from: state.start, now: now, to: iqama)
        }
    }

    /// From `start`, or `now` when there is none; never later than `now` or than `target`.
    init(event: PrayerCountdown.Event, from start: Date?, now: Date, to target: Date) {
        self.event = event
        let from = min(start ?? now, now)
        interval = from...max(from, target)
    }

    /// The time left, ticking each second: «١:٢٣:٤٥», «٩:٥٩».
    var timer: Text {
        Text(timerInterval: interval, countsDown: true)
    }
}

// MARK: - The day and the adhkar ring

struct DayTimelineEntry: TimelineEntry {
    let date: Date
    let state: PrayerWidgetState?
    let day: PrayerWidgetDay?
    let zone: TimeZone
}

/// The day widget's and the adhkar ring's timeline (``PrayerWidgetSnapshot/dayTimeline(from:limit:)``): the prayer
/// timeline's changes and each midnight.
struct DayTimelineProvider: TimelineProvider {
    /// Entries in one timeline: about two days, each with its midnight.
    static let entryLimit = 40

    func placeholder(in context: Context) -> DayTimelineEntry {
        Self.sample
    }

    func getSnapshot(in context: Context, completion: @escaping (DayTimelineEntry) -> Void) {
        let entry = Self.entries(from: Date(), limit: 1)[0]
        completion(context.isPreview && entry.day == nil ? Self.sample : entry)
    }

    /// Read again as the prayer widget is (``PrayerTimelineProvider``).
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayTimelineEntry>) -> Void) {
        let now = Date()
        let entries = Self.entries(from: now, limit: Self.entryLimit)
        let last = entries.last?.date ?? now
        let soonest = now.addingTimeInterval(entries.count == 1 && entries[0].day == nil ? 15 * 60 : 60 * 60)
        let next = FinishedActivities.nextRead(max(last, soonest), now: now)
        FinishedActivities.reply(Timeline(entries: entries, policy: .after(next)), at: now, to: completion)
    }

    /// At least one entry.
    private static func entries(from now: Date, limit: Int) -> [DayTimelineEntry] {
        guard let snapshot = PrayerWidgetStore.load() else {
            return [DayTimelineEntry(date: now, state: nil, day: nil, zone: .current)]
        }
        let zone = TimeZone(identifier: snapshot.zone) ?? .current
        return snapshot.dayTimeline(from: now, limit: limit).map {
            DayTimelineEntry(date: $0.date, state: $0.state, day: $0.day, zone: zone)
        }
    }

    /// The widget gallery's example: Asr's adhan 48 minutes ago, Maghrib in 88, the morning adhkar done and 10 of the
    /// evening's 24.
    private static var sample: DayTimelineEntry {
        let now = Date()
        let zone = TimeZone.current
        let today = SessionCalendar.localDate(of: now, in: zone)
        let times: [(prayer: PrayerTime, minutes: Double, iqama: Double?)] = [
            (.fajr, -630, 25), (.sunrise, -548, nil), (.dhuhr, -230, 20),
            (.asr, -48, 20), (.maghrib, 88, 10), (.isha, 178, 20),
        ]
        let prayers = times.map { time in
            PrayerWidgetSnapshot.Prayer(
                prayer: time.prayer, adhan: now.addingTimeInterval(time.minutes * 60),
                iqama: time.iqama.map { now.addingTimeInterval((time.minutes + $0) * 60) }, day: today)
        }
        let adhkar = PrayerWidgetAdhkar(date: today,
                                        morning: PrayerWidgetAdhkar.Progress(done: 26, total: 26, complete: true),
                                        evening: PrayerWidgetAdhkar.Progress(done: 10, total: 24, complete: false))
        let snapshot = PrayerWidgetSnapshot(zone: zone.identifier, prayers: prayers, hijriOffset: 0, adhkar: adhkar)
        let entry = snapshot.dayTimeline(from: now, limit: 1)[0]
        return DayTimelineEntry(date: now, state: entry.state, day: entry.day, zone: zone)
    }
}

struct DayWidgetView: View {
    let entry: DayTimelineEntry

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar-EG"))
            .containerBackground(for: .widget) { colors.paper }
            // The المواقيت tab; each adhkar row opens its deck (spec/routes.md).
            .widgetURL(URL(string: "athkar://prayers"))
    }

    private var colors: WidgetColors { WidgetColors(colorScheme) }
    /// In the tinted and clear Home Screens the system draws the widget in one color, so the marked prayer is
    /// outlined instead of filled.
    private var fullColor: Bool { renderingMode == .fullColor }

    @ViewBuilder private var content: some View {
        if let day = entry.day {
            VStack(spacing: 8) {
                header(day)
                HStack(spacing: 3) {
                    ForEach(day.prayers, id: \.adhan) { prayer in
                        cell(prayer)
                    }
                }
                if let adhkar = day.adhkar {
                    HStack(spacing: 6) {
                        row(.morning, adhkar.morning)
                        row(.evening, adhkar.evening)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("مواقيت الصلاة")
                    .font(.headline)
                    .widgetAccentable()
                Text("افتح التطبيق وحدّد موقعك لعرضها.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// «الثلاثاء ٦ رجب ١٤٤٨» beside what the widget counts down to: «المغرب بعد ١:٢٨:١٤».
    private func header(_ day: PrayerWidgetDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Self.dateLine(day))
                .fixedSize()
            countdownLine
                .monospacedDigit()
                .foregroundStyle(fullColor ? AnyShapeStyle(colors.accent) : AnyShapeStyle(HierarchicalShapeStyle.primary))
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .widgetAccentable()
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
    }

    @ViewBuilder private var countdownLine: some View {
        if let state = entry.state {
            if let countdown = Countdown(state, at: entry.date) {
                Text("\(PrayerWidgetView.title(countdown, state.prayer)) بعد \(countdown.timer)")
            } else {
                Text("\(PrayerWidgetView.name(state.prayer)) الآن")
            }
        }
    }

    /// One time of the day, «المغرب» over «٥:٠٨»: marked while the widget counts down to it or it is current, faded
    /// once past.
    private func cell(_ prayer: PrayerWidgetSnapshot.Prayer) -> some View {
        let marked = entry.state.map { $0.prayer == prayer.prayer && $0.adhan == prayer.adhan } ?? false
        let past = !marked && prayer.adhan <= entry.date
        return VStack(spacing: 2) {
            Text(PrayerWidgetView.name(prayer.prayer))
                .font(.caption.weight(.semibold))
            Text(shortTime(prayer.adhan))
                .font(.caption2)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .foregroundStyle(marked && fullColor ? AnyShapeStyle(colors.accent) : AnyShapeStyle(HierarchicalShapeStyle.primary))
        .background {
            if marked {
                if fullColor {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.accentSoft)
                } else {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(HierarchicalShapeStyle.primary, lineWidth: 1.5)
                }
            }
        }
        .opacity(past ? 0.45 : 1)
        .widgetAccentable(marked)
    }

    /// «أذكار الصباح ✓» or «أذكار المساء ١٠ من ٢٤», opening that deck.
    private func row(_ period: Period, _ progress: PrayerWidgetAdhkar.Progress) -> some View {
        let title = period == .morning ? "أذكار الصباح" : "أذكار المساء"
        let count = "\(Self.number(progress.done)) من \(Self.number(progress.total))"
        let label: String = progress.complete ? "\(title) مكتملة" : "\(title): \(count)"
        return Link(destination: URL(string: "athkar://\(period.rawValue)")!) {
            HStack(spacing: 4) {
                Text(title)
                Spacer(minLength: 2)
                if progress.complete {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                } else {
                    Text(count)
                        .monospacedDigit()
                }
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .foregroundStyle(progress.complete && fullColor
                             ? AnyShapeStyle(colors.completed) : AnyShapeStyle(HierarchicalShapeStyle.primary))
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(wash(progress.complete ? colors.completedSoft : colors.raised)))
        }
        .accessibilityLabel(label)
    }

    /// `color` in full color; a faint wash of the one color otherwise.
    private func wash(_ color: Color) -> AnyShapeStyle {
        fullColor ? AnyShapeStyle(color) : AnyShapeStyle(HierarchicalShapeStyle.primary.opacity(0.12))
    }

    /// «٥:٠٨», without «م».
    private func shortTime(_ instant: Date) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG"))
            .hour(.defaultDigits(amPM: .omitted)).minute()
        style.timeZone = entry.zone
        return instant.formatted(style)
    }

    /// The weekday and the Hijri date (Umm al-Qura, moved by the user's offset), as the app's home row writes it:
    /// «الثلاثاء ٦ رجب ١٤٤٨». A snapshot without the offset, from an earlier version, shows the Gregorian date:
    /// «الثلاثاء ١٥ ديسمبر».
    static func dateLine(_ day: PrayerWidgetDay) -> String {
        let utc = TimeZone(identifier: "UTC")!
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = utc
        let parts = day.date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let noon = gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return "" }
        let locale = Locale(identifier: "ar-EG")
        var weekday = Date.FormatStyle(locale: locale).weekday(.wide)
        weekday.timeZone = utc
        guard let offset = day.hijriOffset else {
            var date = Date.FormatStyle(locale: locale).day().month(.wide)
            date.timeZone = utc
            return "\(noon.formatted(weekday)) \(noon.formatted(date))"
        }
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = utc
        let shifted = hijri.date(byAdding: .day, value: offset, to: noon) ?? noon
        var date = Date.FormatStyle(locale: locale, calendar: hijri).day().month(.wide).year()
        date.timeZone = utc
        return "\(noon.formatted(weekday)) \(shifted.formatted(date).replacingOccurrences(of: " هـ", with: ""))"
    }

    /// «٢٤».
    static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "ar-EG")))
    }
}

/// The adhkar ring: the period's adhkar done out of all, around its name and the count, or a check once all are done.
/// Tapping it opens that period's deck.
struct AdhkarRingView: View {
    let entry: DayTimelineEntry

    var body: some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar-EG"))
            .containerBackground(for: .widget) {
                // The gauge has a track of its own.
                if progress == nil { AccessoryWidgetBackground() }
            }
            // The period's deck (spec/routes.md).
            .widgetURL(URL(string: "athkar://\(period.rawValue)"))
    }

    private var period: Period { entry.day?.period ?? .morning }
    private var progress: PrayerWidgetAdhkar.Progress? { entry.day?.adhkar?[period] }
    private var title: String { period == .morning ? "الصباح" : "المساء" }

    @ViewBuilder private var content: some View {
        if let progress {
            let count = "\(DayWidgetView.number(progress.done)) من \(DayWidgetView.number(progress.total))"
            let label: String = progress.complete ? "أذكار \(title) مكتملة" : "أذكار \(title): \(count)"
            Gauge(value: Double(progress.done), in: 0...Double(max(progress.total, 1))) {
                Text("أذكار \(title)")
            } currentValueLabel: {
                VStack(spacing: 0) {
                    Text(title)
                        .font(.caption2)
                    if progress.complete {
                        Image(systemName: "checkmark")
                            .font(.caption.bold())
                    } else {
                        Text(count)
                            .font(.caption2.bold())
                            .monospacedDigit()
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
            .accessibilityLabel(label)
        } else {
            // No adhkar in a snapshot from an earlier version, or no snapshot.
            VStack(spacing: 0) {
                Image(systemName: period == .morning ? "sun.max" : "moon")
                    .font(.title3)
                Text(title)
                    .font(.caption2)
            }
            .widgetAccentable()
        }
    }
}

/// The app's «الكلاسيكي» colors (`Athkar/Design/Palette.swift`) for the Home Screen widgets: the card they sit on, a
/// well set into it, terracotta and the completed green. Text is the system's primary and secondary, so it reads on
/// StandBy's black too.
struct WidgetColors {
    let paper: Color
    let raised: Color
    let accent: Color
    let accentSoft: Color
    let completed: Color
    let completedSoft: Color

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            paper = Self.rgb(0x38342d)
            raised = Self.rgb(0x2b2823)
            accent = Self.rgb(0xf0b59c)
            accentSoft = Self.rgb(0x4a362c)
            completed = Self.rgb(0x86c79d)
            completedSoft = Self.rgb(0x233a2c)
        } else {
            paper = Self.rgb(0xfefcf8)
            raised = Self.rgb(0xf9f5ee)
            accent = Self.rgb(0x74281b)
            accentSoft = Self.rgb(0xf3e5da)
            completed = Self.rgb(0x2e6a4e)
            completedSoft = Self.rgb(0xe2ebdf)
        }
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
              blue: Double(hex & 0xff) / 255)
    }
}
