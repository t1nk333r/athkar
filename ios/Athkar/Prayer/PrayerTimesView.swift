import AthkarCore
import SwiftUI

/// The المواقيت tab: the day in large Naskh with the Moon's phase, the prayer counted to with its time left (the next
/// adhan or, after an adhan, its iqama) in a ring that fills as it nears, when the Asr or Isha under way leaves its
/// time, the day's six times with their symbols, the iqamas, the start of «الإشراق», midnight and the night's last
/// third; the location that produced them, and the calculation settings (NATIVE_APP_PLAN.md §7.3). A tap on a time
/// still to come shows the time left to it, in the row or in a bubble over it (``TimeLeftStyle``), for a few seconds.
struct PrayerTimesView: View {
    let model: PrayerTimesModel
    let reminders: ReminderModel
    var timeLeftStyle: TimeLeftStyle = .inline

    @Environment(\.palette) private var palette
    @Environment(AdhanPlayer.self) private var adhan: AdhanPlayer?
    @State private var showsSettings = false
    @State private var showsReminders = false
    private let cities = CityDirectory.shared
    @State private var showsManualLocation = false
    /// The time left shown on a tapped row, until it times out, the row is tapped again or another row is tapped.
    @State private var timeLeft: TimeLeftTap?

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if model.location == nil {
                    noLocation
                } else {
                    LocationChip(model: model)
                    dayNavigator
                    if model.dayOffset == 0 {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            countdown(now: context.date)
                        }
                    }
                    // Redrawn every minute, so the marked time moves on at each adhan, iqama and sunrise.
                    TimelineView(.everyMinute) { context in
                        times(now: context.date)
                    }
                    prohibitedNote
                    locationCard
                }
                links
            }
            .padding(.top, 8)
            // A little space between the last card and the tab bar.
            .padding(.bottom, 5)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: timeLeft?.token) {
            guard let shown = timeLeft else { return }
            try? await Task.sleep(for: .seconds(timeLeftStyle == .inline ? 4 : 3))
            guard !Task.isCancelled, timeLeft?.token == shown.token else { return }
            withAnimation(.easeOut(duration: 0.2)) { timeLeft = nil }
        }
        .onChange(of: model.dayOffset) { timeLeft = nil }
        .task { await cities.load() }
        .sheet(isPresented: $showsReminders) {
            PrayerRemindersView(reminders: reminders, prayer: model)
                .adhanBar(adhan)
                .environment(\.palette, palette)
        }
        .sheet(isPresented: $showsSettings) {
            PrayerSettingsView(model: model)
                .adhanBar(adhan)
                .environment(\.palette, palette)
        }
        .sheet(isPresented: $showsManualLocation) {
            // With a location, «إضافة مدينة» adds a city beside it; the first one is entered by hand.
            ManualLocationView(title: model.location == nil ? "إدخال الموقع يدويًا" : "إضافة مدينة") {
                latitude, longitude, label in
                model.setManualLocation(latitude: latitude, longitude: longitude, label: label)
            }
            .adhanBar(adhan)
            .environment(\.palette, palette)
        }
    }

    /// «تنبيهات الصلاة» and «إعدادات الحساب»: two rows of one card, as المزيد lists its sections.
    private var links: some View {
        VStack(spacing: 0) {
            linkRow("تنبيهات الصلاة", systemImage: "bell", identifier: "prayer.reminders") { showsReminders = true }
            Rule()
            linkRow("إعدادات الحساب", systemImage: "slider.horizontal.3", identifier: "prayer.settings") {
                showsSettings = true
            }
        }
        .card(palette)
    }

    private func linkRow(_ title: String, systemImage: String, identifier: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.accentStrong)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.backward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 2)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: No location

    private var noLocation: some View {
        VStack(spacing: 12) {
            Text("حدّد موقعك لعرض مواقيت الصلاة")
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.textPrimary)
            Text("يُطلب الموقع مرة واحدة، ويُحفظ على جهازك بدقة تقريبية (نحو كيلومتر) ولا يُرسل إلى أي جهة.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
            locationButtons
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .card(palette)
    }

    private var locationButtons: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    Task { await model.locate() }
                } label: {
                    HStack(spacing: 6) {
                        if model.isLocating { ProgressView() } else { Image(systemName: "location.fill") }
                        // From a city chosen by hand it adds or activates «الموقع الحالي» instead of refreshing it.
                        Text(model.location == nil ? "تحديد الموقع"
                             : model.location?.source == .device ? "تحديث الموقع" : "الموقع الحالي")
                    }
                    .pill(palette, prominent: true)
                }
                .buttonStyle(.plain)
                .disabled(model.isLocating)
                .accessibilityIdentifier("prayer.locate")
                Button {
                    showsManualLocation = true
                } label: {
                    Text(model.location == nil ? "إدخال يدوي" : "إضافة مدينة").pill(palette, prominent: false)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("prayer.manual")
            }
            if let problem = model.locationProblem {
                Text(problem)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("prayer.locationProblem")
            }
        }
    }

    // MARK: Day

    /// The day on screen: its weekday and Hijri day in large Naskh, the Moon's phase beside the weekday, the
    /// Gregorian date and the Hijri year under them, and arrows to the days around it.
    private var dayNavigator: some View {
        let date = PrayerTimesModel.localDate(daysFromToday: model.dayOffset, now: Date(), in: model.zone)
        let hijri = PrayerDates.hijriDay(date, offset: model.settings.hijriOffset)
        let gregorian = PrayerDates.gregorianDate(date)
        return VStack(spacing: 4) {
            HStack(spacing: 0) {
                dayButton("اليوم السابق", systemImage: "chevron.backward", offset: model.dayOffset - 1)
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: PrayerDates.moonPhase(hijriDay: hijri.number))
                                .font(.title3)
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(palette.textSecondary)
                                // The lit side is the sky's, not the reading direction's.
                                .environment(\.layoutDirection, .leftToRight)
                                .accessibilityHidden(true)
                            Text(PrayerDates.weekday(date))
                                .font(Self.dayFont)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        Text(model.dayOffset == 0 ? "اليوم، " + gregorian : gregorian)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(palette.textSecondary)
                            .accessibilityIdentifier("prayer.date")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(hijri.dayMonth)
                            .font(Self.dayFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(hijri.year)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("prayer.hijri")
                }
                .foregroundStyle(palette.textPrimary)
                dayButton("اليوم التالي", systemImage: "chevron.forward", offset: model.dayOffset + 1)
            }
            if model.dayOffset != 0 {
                Button("العودة إلى اليوم") { model.showDay(0) }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.accentStrong)
                    .frame(minHeight: 32)
                    .accessibilityIdentifier("prayer.today")
            }
        }
        .padding(.vertical, 8)
        .card(palette)
    }

    /// The weekday and the Hijri day: Uthman Taha, as the ayah markers, scaled with the text size.
    private static let dayFont = Font.custom(ReadingFont.quranName, size: 28, relativeTo: .title)

    private func dayButton(_ label: String, systemImage: String, offset: Int) -> some View {
        Button {
            model.showDay(offset)
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(.bold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.textSecondary)
        .accessibilityLabel(label)
        .accessibilityIdentifier(offset > model.dayOffset ? "prayer.nextDay" : "prayer.previousDay")
    }

    // MARK: Countdown

    /// The prayer counted to, large: before its adhan «الصلاة القادمة» with the adhan's time, after it «الصلاة
    /// الحالية» with the iqama's, and the time left under it in the accent. The symbol's ring fills from the last adhan
    /// or iqama to the event counted to. Under them, during Asr and Isha, when that prayer leaves its time
    /// (spec/night/exit.md).
    @ViewBuilder
    private func countdown(now: Date) -> some View {
        if let next = model.countdown(now: now) {
            let at = ArabicFormat.time(next.at, in: model.zone)
            let target = next.event == .adhan ? at : "الإقامة " + at
            let remaining = PrayerDates.remaining(from: now, to: next.at)
            let lookup = { (date: String) in model.schedule(on: date) }
            let progress = next.start(before: now, in: model.zone, delays: model.iqama, schedule: lookup)
                .map { next.progress(at: now, from: $0) }
            let exit = PrayerExit.at(now, in: model.zone, asrSchool: model.settings.asrSchool, schedule: lookup)
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.event == .adhan ? "الصلاة القادمة" : "الصلاة الحالية")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(palette.accentStrong)
                        Text(PrayerNames.name(next.prayer))
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PrayerSymbol(time: next.prayer, size: 60, tint: palette.accentStrong, progress: progress)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(target)
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(palette.textPrimary)
                        Text(remaining)
                            .font(.largeTitle.weight(.bold).monospacedDigit())
                            .foregroundStyle(palette.accentStrong)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(PrayerNames.counting(to: next))، \(at)، بعد \(remaining)")
                .accessibilityIdentifier("prayer.countdown")
                if let exit {
                    Text(PrayerNames.exit(exit, now: now, in: model.zone))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(exit.phase == .necessity ? palette.warning : palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("prayer.exit")
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 14)
            .card(palette)
        }
    }

    // MARK: Times

    private func times(now: Date) -> some View {
        let schedule = model.shownSchedule
        let highlighted = model.dayOffset == 0
            ? Self.highlighted(model.countdown(now: now), in: schedule, now: now) : nil
        return VStack(spacing: 0) {
            ForEach(Array(PrayerTime.allCases.enumerated()), id: \.element) { index, time in
                if index > 0 { Rule() }
                let isNext = highlighted == time
                let ink = isNext ? palette.accentStrong : palette.textPrimary
                HStack(spacing: 12) {
                    Text(PrayerNames.name(time))
                        .font(.title3.weight(isNext ? .bold : .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PrayerSymbol(time: time, size: 40, tint: isNext ? palette.accentStrong : palette.textSecondary)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(value(time, in: schedule))
                            .font(.title3.weight(isNext ? .bold : .semibold).monospacedDigit())
                        if let left = inlineTimeLeft("prayer.time.\(time.rawValue)") {
                            left
                        } else if let schedule, let detail = detail(time, in: schedule) {
                            Text(detail)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(isNext ? palette.accentStrong : palette.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
                .frame(minHeight: 60)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("prayer.time.\(time.rawValue)")
                .timeLeftTap(timeLeftRow("prayer.time.\(time.rawValue)", at: instant(time, in: schedule), now: now))
            }
            Rule()
            midnight(now: now)
            Rule()
            lastThird(now: now)
        }
        .card(palette)
    }

    /// The time the table marks today: the prayer counted to (the next adhan's, or the one whose iqama is still
    /// ahead), or sunrise once Fajr's iqama has passed and the sun has not yet risen, since sunrise ends Fajr's time.
    static func highlighted(_ countdown: PrayerCountdown?, in schedule: PrayerSchedule?, now: Date = Date())
        -> PrayerTime? {
        guard let countdown, countdown.date == schedule?.localDate else { return nil }
        if countdown.event == .adhan, let sunrise = schedule?.sunrise, now < sunrise, sunrise < countdown.at {
            return .sunrise
        }
        return countdown.prayer
    }

    /// «منتصف الليل» of the night after the shown day's Maghrib; today, of the night under way until Fajr
    /// (spec/night/night.md, "Midnight").
    private func midnight(now: Date) -> some View {
        let midnight = model.dayOffset == 0
            ? Midnight.tonight(at: now, in: model.zone) { model.nightTimes(on: $0) }
            : model.shownSchedule.flatMap { Midnight.night(after: $0.localDate) { model.nightTimes(on: $0) } }
        return nightRow("منتصف الليل", symbol: PrayerSymbol.midnight, at: midnight?.at, isNow: false,
                        id: "prayer.time.midnight", now: now)
    }

    /// «الثلث الأخير» of the night after the shown day's Maghrib; today, of the night under way until Fajr, marked
    /// «الآن» while it lasts (spec/night/night.md).
    private func lastThird(now: Date) -> some View {
        let third = model.dayOffset == 0
            ? LastThird.tonight(at: now, in: model.zone) { model.nightTimes(on: $0) }
            : model.shownSchedule.flatMap { LastThird.night(after: $0.localDate) { model.nightTimes(on: $0) } }
        return nightRow("الثلث الأخير", symbol: PrayerSymbol.lastThird, at: third?.start,
                        isNow: third?.contains(now) == true, id: "prayer.time.lastThird", now: now)
    }

    /// A time of the night under the six: quieter than they are, unless it is under way («الآن»).
    private func nightRow(_ title: String, symbol: String, at instant: Date?, isNow: Bool, id: String,
                          now: Date) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.title3.weight(isNow ? .bold : .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            PrayerSymbol(name: symbol, size: 40, tint: isNow ? palette.accentStrong : palette.textSecondary)
            VStack(alignment: .trailing, spacing: 2) {
                Text(instant.map { ArabicFormat.time($0, in: model.zone) } ?? "—")
                    .font(.title3.weight(isNow ? .bold : .semibold).monospacedDigit())
                if isNow {
                    Text("الآن")
                        .font(.caption.weight(.semibold))
                } else if let left = inlineTimeLeft(id) {
                    left
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(isNow ? palette.accentStrong : palette.textSecondary)
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .timeLeftTap(timeLeftRow(id, at: instant, now: now))
    }

    /// The five times behind the home row's «وقت نهي» notice (``ProhibitedTime``), as Ibn Baz's fatwa lists
    /// them, with what may still be prayed in them.
    private var prohibitedNote: some View {
        let sunrise = ArabicFormat.minutesLeft(Int(ProhibitedTime.afterSunrise / 60))
        let zenith = ArabicFormat.minutesLeft(Int(ProhibitedTime.beforeDhuhr / 60))
        return Text("""
            أوقات النهي عن الصلاة خمسة، كما في فتوى الشيخ ابن باز، وينبّه إليها صف المواقيت في أعلى صفحة الأذكار:
            ١. من طلوع الفجر حتى طلوع الشمس.
            ٢. من طلوع الشمس حتى ترتفع قيد رمح، نحو \(sunrise).
            ٣. عند استواء الشمس قبيل الظهر حتى تزول، نحو \(zenith).
            ٤. من صلاة العصر حتى تصفرّ الشمس، قرب أن يصير ظل الشيء مثليه.
            ٥. من اصفرار الشمس حتى تغرب.
            ويُصلّى فيها ما فات من الفرائض، وذوات الأسباب كتحية المسجد وسنة الوضوء.
            """)
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .accessibilityIdentifier("prayer.prohibited")
    }

    /// The instant a row of the six stands for, or nil when it has none (an Asr the calculation could not place).
    private func instant(_ time: PrayerTime, in schedule: PrayerSchedule?) -> Date? {
        guard let schedule, !(time == .asr && schedule.asrClamped) else { return nil }
        return schedule[time]
    }

    // MARK: Time left

    /// The time left on the row `id` when it shows in the row: under the time, in the accent, in place of its line.
    private func inlineTimeLeft(_ id: String) -> Text? {
        guard timeLeftStyle == .inline, let timeLeft, timeLeft.id == id else { return nil }
        return Text(timeLeft.text)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(palette.accentStrong)
    }

    /// What the row `id` needs to show its time left: what it shows now, how, and its tap.
    private func timeLeftRow(_ id: String, at instant: Date?, now: Date) -> TimeLeftRow {
        TimeLeftRow(shown: timeLeft?.id == id ? timeLeft?.text : nil, style: timeLeftStyle, palette: palette,
                    isUpcoming: instant.map { $0 > now } ?? false) { tapped(id, at: instant) }
    }

    /// A tap on the row `id`: «بعد …» to `instant` when it is still to come, measured now and not at the last minute
    /// the table was drawn; the same row tapped again hides it. A time already past does nothing.
    private func tapped(_ id: String, at instant: Date?) {
        let now = Date()
        guard let instant, instant > now else { return }
        if timeLeft?.id == id {
            withAnimation(.easeOut(duration: 0.2)) { timeLeft = nil }
            return
        }
        let minutes = max(1, Int((instant.timeIntervalSince(now) / 60).rounded(.up)))
        let text = "بعد " + ArabicFormat.timeLeft(minutes: minutes)
        withAnimation(.easeOut(duration: 0.2)) { timeLeft = TimeLeftTap(id: id, text: text) }
        AccessibilityNotification.Announcement(text).post()
    }

    private func value(_ time: PrayerTime, in schedule: PrayerSchedule?) -> String {
        guard let schedule else { return "—" }
        if time == .asr, schedule.asrClamped { return "غير محدد" }
        guard let instant = schedule[time] else { return "—" }
        return ArabicFormat.time(instant, in: schedule.zone)
    }

    /// The line under a time: when the sun has risen enough for «صلاة الإشراق» (the end of the sunrise
    /// ``ProhibitedTime``), each prayer's iqama, and on a Friday that Dhuhr's follows the khutbah.
    private func detail(_ time: PrayerTime, in schedule: PrayerSchedule) -> String? {
        if time == .sunrise {
            return schedule.sunrise.map { "بداية الإشراق " + ArabicFormat.time($0 + ProhibitedTime.afterSunrise,
                                                                              in: schedule.zone) }
        }
        if let prayer = ObligatoryPrayer(rawValue: time.rawValue), model.iqama[prayer] > 0,
           IqamaDelays.followsKhutbah(time, in: schedule) {
            return "الإقامة بعد الخطبة"
        }
        return model.iqama.iqama(of: time, in: schedule).map { "الإقامة " + ArabicFormat.time($0, in: schedule.zone) }
    }

    // MARK: Location

    private var locationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let location = model.location {
                if let city = location.label ?? cities.nearestName(location) {
                    Text(city)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                        .accessibilityIdentifier("prayer.city")
                }
                Text("الموقع: \(PrayerDates.coordinates(location.latitude, location.longitude))"
                     + (location.source == .manual ? " (يدوي)" : ""))
                    .accessibilityIdentifier("prayer.location")
                if let updated = location.updatedAt {
                    Text("آخر تحديث: " + updated.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened,
                                                                             locale: Locale(identifier: "ar-EG"))))
                }
                Text("المنطقة الزمنية: \(model.zone.identifier)")
                Text("طريقة الحساب: \(PrayerNames.method(model.settings.method))")
                    .accessibilityIdentifier("prayer.method")
            }
            locationButtons
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(palette.textSecondary)
        .padding(.vertical, 12).padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(palette)
    }
}

/// How a tap on a time still to come in «أوقات الصلاة» shows the time left to it, chosen in الإعدادات: under the time,
/// in place of its line, on a tinted row, or in a bubble over the row.
enum TimeLeftStyle: String, CaseIterable, Identifiable, Sendable {
    case inline, bubble

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inline: "في الصف"
        case .bubble: "فقاعة"
        }
    }
}

/// A time left on screen: the row it is on, its words, and a token that tells a tap from the one before it.
private struct TimeLeftTap {
    let id: String
    let text: String
    let token = UUID()
}

/// A prayer table row's part in showing its time left.
private struct TimeLeftRow {
    /// «بعد …» while this row shows it.
    let shown: String?
    let style: TimeLeftStyle
    let palette: Palette
    /// The row's time is still to come, so a tap shows the time left to it.
    let isUpcoming: Bool
    let tap: () -> Void
}

private extension View {
    /// The row tinted while it shows its time left in place, or the bubble over it; and the tap that shows it.
    func timeLeftTap(_ row: TimeLeftRow) -> some View {
        background {
            if row.shown != nil, row.style == .inline {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(row.palette.accentSoft)
            }
        }
        .overlay(alignment: .top) {
            if let text = row.shown, row.style == .bubble {
                TimeLeftBubble(text: text, palette: row.palette)
                    // Its point rests on the row's top edge.
                    .alignmentGuide(.top) { $0[.bottom] - 4 }
                    .transition(.opacity.combined(with: .offset(y: 4)))
                    .accessibilityHidden(true)
            }
        }
        // Over the row above it, which comes first in the card.
        .zIndex(row.shown == nil ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture(perform: row.tap)
        .accessibilityAddTraits(row.isUpcoming ? .isButton : [])
        .accessibilityHint(row.isUpcoming ? "يعرض الوقت المتبقي" : "")
    }
}

/// «بعد …» in the accent, pointing down at the row it is for.
private struct TimeLeftBubble: View {
    let text: String
    let palette: Palette

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(palette.onAccent)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.accent))
            .padding(.bottom, 6)
            .background(alignment: .bottom) {
                DownPointer().fill(palette.accent).frame(width: 12, height: 6)
            }
    }
}

private struct DownPointer: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// The place the times are for, at the top of «أوقات الصلاة» and «القبلة»: the active city's name, or the nearest
/// bundled city («عنيزة، السعودية»), found on the device with no lookup sent anywhere, or the coordinates until the list
/// has loaded. A tap opens the saved cities (``CityListView``). For a location from the device, the round button beside
/// it asks for it again, as «تحديث الموقع» does, and a refusal shows under it; a location entered by hand has no button,
/// so a tap cannot replace it.
struct LocationChip: View {
    let model: PrayerTimesModel

    @Environment(\.palette) private var palette
    @Environment(AdhanPlayer.self) private var adhan: AdhanPlayer?
    @State private var showsCities = false
    private let cities = CityDirectory.shared

    var body: some View {
        if let location = model.location {
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    if location.source == .device { refresh }
                    Button {
                        showsCities = true
                    } label: {
                        HStack(spacing: 6) {
                            Text(cities.name(location))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.accentStrong)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, location.source == .device ? 0 : 12)
                        .padding(.leading, location.source == .device ? 0 : 12)
                        .padding(.trailing, 6)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("يفتح قائمة المدن")
                    .accessibilityIdentifier("location.chip")
                }
                .padding(.leading, 2)
                .padding(.trailing, 12)
                .background(Capsule().fill(palette.surface))
                if let problem = model.locationProblem {
                    Text(problem)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("location.chip.problem")
                }
            }
            .frame(maxWidth: .infinity)
            .task { await cities.load() }
            // Deleting the last city removes the chip with its sheet: the list must not come back with the next city.
            .onDisappear { showsCities = false }
            .sheet(isPresented: $showsCities) {
                CityListView(model: model)
                    .adhanBar(adhan)
                    .environment(\.palette, palette)
            }
        }
    }

    private var refresh: some View {
        Button {
            Task { await model.locate() }
        } label: {
            Group {
                if model.isLocating {
                    ProgressView().tint(palette.onAccent)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.footnote.weight(.bold))
                }
            }
            .foregroundStyle(palette.onAccent)
            .frame(width: 32, height: 32)
            .background(Circle().fill(palette.accent))
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(model.isLocating)
        .accessibilityLabel("تحديث الموقع")
        .accessibilityIdentifier("location.chip.refresh")
    }
}

/// A time's symbol in a ring: the sun rising, risen, high, lower, setting, then the night, its middle and its last
/// third. With a `progress`, the ring fills clockwise from the top in the tint that far.
private struct PrayerSymbol: View {
    let name: String
    let size: CGFloat
    let tint: Color
    var progress: Double?

    @Environment(\.palette) private var palette

    init(time: PrayerTime, size: CGFloat, tint: Color, progress: Double? = nil) {
        self.init(name: Self.name(time), size: size, tint: tint)
        self.progress = progress
    }

    init(name: String, size: CGFloat, tint: Color) {
        self.name = name
        self.size = size
        self.tint = tint
    }

    /// «منتصف الليل».
    static let midnight = "moon"
    /// «الثلث الأخير».
    static let lastThird = "moon.haze"

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size * 0.42, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .overlay { Circle().strokeBorder(palette.border) }
            .overlay {
                if let progress {
                    Circle()
                        .inset(by: 1.5)
                        .trim(from: 0, to: progress)
                        .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .accessibilityHidden(true)
    }

    static func name(_ time: PrayerTime) -> String {
        switch time {
        case .fajr: "sunrise"
        case .sunrise: "sun.horizon"
        case .dhuhr: "sun.max"
        case .asr: "sun.min"
        case .maghrib: "sunset"
        case .isha: "moon.stars"
        }
    }
}

// MARK: - Settings

/// Method, Asr school, high-latitude rule, per-prayer minute adjustments and the Hijri offset, as cards on the page
/// (``PageSection``), like الإعدادات.
struct PrayerSettingsView: View {
    let model: PrayerTimesModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    var body: some View {
        NavigationStack {
            List {
                // Closures, not the model's methods: converting a method reference to Binding's
                // @isolated(any) setter crashes Xcode 26's Swift 6.3 compiler (DeckCardView's target picker).
                PageSection {
                    Picker(selection: Binding(get: { model.settings.method }, set: { model.setMethod($0) })) {
                        ForEach(CalculationMethod.allCases, id: \.self) { method in
                            Text(PrayerNames.method(method)).tag(method)
                        }
                    } label: {
                        rowTitle("طريقة الحساب")
                    }
                    .accessibilityIdentifier("prayer.settings.method")
                    Picker("مذهب العصر",
                           selection: Binding(get: { model.settings.asrSchool }, set: { model.setAsrSchool($0) })) {
                        Text("الجمهور").tag(AsrSchool.standard)
                        Text("الحنفي").tag(AsrSchool.hanafi)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("prayer.settings.asrSchool")
                    Picker(selection: Binding(get: { model.settings.highLatitudeRule },
                                              set: { model.setHighLatitudeRule($0) })) {
                        ForEach(HighLatitudeRule.allCases, id: \.self) { rule in
                            Text(PrayerNames.highLatitudeRule(rule)).tag(rule)
                        }
                    } label: {
                        rowTitle("خطوط العرض العالية")
                    }
                } footer: {
                    Text("يحدد خيار «خطوط العرض العالية» كيف يُقدَّر الفجر والعشاء حيث لا يغيب الشفق.")
                }
                PageSection("الإقامة بعد الأذان") {
                    ForEach(ObligatoryPrayer.allCases, id: \.self) { prayer in
                        Stepper(value: Binding(get: { model.iqama[prayer] }, set: { model.setIqama($0, for: prayer) }),
                                in: IqamaDelays.range) {
                            stepperLabel(PrayerNames.name(prayer.time), value: Self.iqama(model.iqama[prayer]))
                        }
                        .accessibilityIdentifier("prayer.settings.iqama.\(prayer.rawValue)")
                    }
                } footer: {
                    Text("بعد كل أذان يعدّ التطبيق الوقت الباقي على الإقامة. القيم الافتراضية مُدد وزارة الشؤون الإسلامية: الفجر ٢٥ دقيقة، "
                         + "والمغرب ١٠، وسائر الصلوات ٢٠. واختر الصفر لإخفاء الإقامة.")
                }
                PageSection("تعديل الأوقات بالدقائق") {
                    ForEach(PrayerTime.allCases, id: \.self) { time in
                        Stepper(value: adjustment(time), in: -30...30) {
                            stepperLabel(PrayerNames.name(time), value: Self.minutes(adjustment(time).wrappedValue))
                        }
                        .accessibilityIdentifier("prayer.settings.adjust.\(time.rawValue)")
                    }
                }
                PageSection {
                    Stepper(value: Binding(get: { model.settings.hijriOffset }, set: { model.setHijriOffset($0) }),
                            in: -2...2) {
                        stepperLabel("تعديل التاريخ الهجري", value: Self.days(model.settings.hijriOffset))
                    }
                } footer: {
                    Text("يغيّر التاريخ المعروض، ويحدّد معه أيام رمضان التي يتغير فيها وقت العشاء (انظر «رمضان»)، وأيام منبّهات الإفطار والسحور والعيد.")
                }
            }
            .pageList()
            .navigationTitle("إعدادات الحساب")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .accessibilityIdentifier("prayer.settings.done")
                }
            }
        }
        .tint(palette.accentStrong)
    }

    private func rowTitle(_ title: String) -> some View {
        Text(title).foregroundStyle(palette.textPrimary)
    }

    private func stepperLabel(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(palette.textPrimary)
            Spacer()
            Text(value)
                .monospacedDigit()
                .foregroundStyle(palette.textSecondary)
        }
    }

    private func adjustment(_ time: PrayerTime) -> Binding<Int> {
        Binding {
            model.settings.adjustments[time]
        } set: { value in
            var adjustments = model.settings.adjustments
            adjustments[time] = value
            model.setAdjustments(adjustments)
        }
    }

    private static func minutes(_ value: Int) -> String {
        value == 0 ? "بلا تعديل" : (value > 0 ? "+" : "−") + ArabicFormat.number(abs(value)) + " د"
    }

    private static func iqama(_ value: Int) -> String {
        value == 0 ? "بلا إقامة" : ArabicFormat.number(value) + " د"
    }

    private static func days(_ value: Int) -> String {
        value == 0 ? "بلا تعديل" : (value > 0 ? "+" : "−") + ArabicFormat.number(abs(value))
            + (abs(value) == 1 ? " يوم" : " يومان")
    }
}

extension PrayerAdjustments {
    subscript(time: PrayerTime) -> Int {
        get {
            switch time {
            case .fajr: fajr
            case .sunrise: sunrise
            case .dhuhr: dhuhr
            case .asr: asr
            case .maghrib: maghrib
            case .isha: isha
            }
        }
        set {
            switch time {
            case .fajr: fajr = newValue
            case .sunrise: sunrise = newValue
            case .dhuhr: dhuhr = newValue
            case .asr: asr = newValue
            case .maghrib: maghrib = newValue
            case .isha: isha = newValue
            }
        }
    }
}

// MARK: - Manual location

/// A city from the bundled list, or latitude and longitude typed in, for users who deny location; Arabic-Indic or
/// Western digits, «٫», «,» or «.». `save` takes the coordinates and, for a city from the list, its name.
struct ManualLocationView: View {
    var title = "إدخال الموقع يدويًا"
    let save: (_ latitude: Double, _ longitude: Double, _ label: String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @State private var query = ""
    @State private var latitude = ""
    @State private var longitude = ""
    @State private var results: [City] = []
    private let cities = CityDirectory.shared

    var body: some View {
        NavigationStack {
            List {
                PageSection("البحث عن مدينة") {
                    TextField("اسم المدينة (مثل الرياض أو Riyadh)", text: $query)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .accessibilityIdentifier("prayer.manual.city")
                    if cities.index == nil {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("تحميل قائمة المدن…").foregroundStyle(palette.textSecondary)
                        }
                    } else if !query.trimmingCharacters(in: .whitespaces).isEmpty, results.isEmpty {
                        Text("لم توجد مدينة بهذا الاسم. جرّب الاسم بالإنجليزية، أو أدخل الإحداثيات أدناه.")
                            .font(.footnote)
                            .foregroundStyle(palette.textSecondary)
                    }
                    ForEach(results) { city in
                        Button {
                            save(city.coordinates.latitude, city.coordinates.longitude, CityDirectory.label(city))
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(CityDirectory.label(city))
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.textPrimary)
                                if !city.arabicNames.isEmpty, let english = city.englishNames.last {
                                    Text(english).font(.caption).foregroundStyle(palette.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("prayer.manual.result.\(city.id)")
                    }
                } footer: {
                    Text("يبحث التطبيق في قائمة مدن مضمّنة فيه، ولا يُرسل ما تكتبه إلى أي جهة. أسماء المدن من GeoNames (CC BY 4.0).")
                }
                PageSection("أو الإحداثيات") {
                    TextField("خط العرض (مثل ٢١٫٤٢)", text: $latitude)
                        .keyboardType(.numbersAndPunctuation)
                        .accessibilityIdentifier("prayer.manual.latitude")
                    TextField("خط الطول (مثل ٣٩٫٨٢)", text: $longitude)
                        .keyboardType(.numbersAndPunctuation)
                        .accessibilityIdentifier("prayer.manual.longitude")
                } footer: {
                    Text("خط العرض بين −٩٠ و٩٠، وخط الطول بين −١٨٠ و١٨٠. يُحفظ بمنزلتين عشريتين.")
                }
            }
            .pageList()
            .foregroundStyle(palette.textPrimary)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        if let coordinates { save(coordinates.0, coordinates.1, nil) }
                        dismiss()
                    }
                    .disabled(coordinates == nil)
                    .accessibilityIdentifier("prayer.manual.save")
                }
            }
            .task { await cities.load() }
            .onChange(of: query) { search() }
            .onChange(of: cities.index == nil) { search() }
        }
        .tint(palette.accentStrong)
    }

    private func search() {
        results = cities.index?.search(query, limit: 20) ?? []
    }

    private var coordinates: (Double, Double)? {
        guard let lat = Self.parse(latitude), let lon = Self.parse(longitude),
              (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        return (lat, lon)
    }

    static func parse(_ text: String) -> Double? {
        var ascii = ""
        for scalar in text.trimmingCharacters(in: .whitespaces).unicodeScalars {
            switch scalar.value {
            case 0x0660...0x0669: ascii.append(Character(Unicode.Scalar(scalar.value - 0x0660 + 0x30)!))
            case 0x06F0...0x06F9: ascii.append(Character(Unicode.Scalar(scalar.value - 0x06F0 + 0x30)!))
            case 0x066B, 0x2C: ascii.append(".") // «٫» and «,»
            case 0x2212: ascii.append("-") // «−»
            default: ascii.unicodeScalars.append(scalar)
            }
        }
        guard let value = Double(ascii), value.isFinite else { return nil }
        return value
    }
}

// MARK: - Wording

enum PrayerNames {
    static func name(_ time: PrayerTime) -> String {
        switch time {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }

    /// When the Asr or Isha under way leaves its time (spec/night/exit.md, "Wording").
    static func exit(_ exit: PrayerExit, now: Date, in zone: TimeZone) -> String {
        let name = Self.name(exit.prayer)
        let remaining = PrayerDates.remaining(from: now, to: exit.at)
        let time = ArabicFormat.time(exit.at, in: zone)
        switch (exit.prayer, exit.phase) {
        case (.asr, .chosen): return "يخرج وقت العصر المختار بعد \(remaining)، نحو \(time)"
        case (_, .necessity): return "وقت ضرورة، يخرج وقت \(name) بالمغرب بعد \(remaining)"
        case (_, .whole): return "يخرج وقت \(name) بالمغرب بعد \(remaining)"
        case (_, .chosen): return "يخرج وقت \(name) المختار بمنتصف الليل بعد \(remaining)، \(time)"
        case (_, .chosenEnded): return "خرج وقت \(name) المختار بمنتصف الليل \(time)"
        }
    }

    /// What a counter counts to: «الصلاة القادمة: الظهر» before the adhan, «إقامة الظهر» after it.
    static func counting(to countdown: PrayerCountdown) -> String {
        switch countdown.event {
        case .adhan: "الصلاة القادمة: \(name(countdown.prayer))"
        case .iqama: "إقامة \(name(countdown.prayer))"
        }
    }

    /// The PWA's five labels first (its settings dialog), then the adhan-swift presets it does not offer.
    static func method(_ method: CalculationMethod) -> String {
        switch method {
        case .mwl: "رابطة العالم الإسلامي"
        case .ummAlQura: "أم القرى"
        case .egyptian: "الهيئة المصرية"
        case .karachi: "جامعة كراتشي"
        case .northAmerica: "أمريكا الشمالية"
        case .dubai: "دبي"
        case .moonsightingCommittee: "لجنة رؤية الهلال"
        case .kuwait: "الكويت"
        case .qatar: "قطر"
        case .singapore: "سنغافورة"
        case .tehran: "طهران"
        case .turkey: "تركيا"
        }
    }

    static func highLatitudeRule(_ rule: HighLatitudeRule) -> String {
        switch rule {
        case .twilightAngle: "زاوية الشفق"
        case .middleOfTheNight: "منتصف الليل"
        case .seventhOfTheNight: "سُبع الليل"
        }
    }
}

enum PrayerDates {
    /// Noon of `localDate`, a safe instant inside that civil day for formatting it.
    private static func noon(_ localDate: String) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = localDate.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// «الجمعة».
    static func weekday(_ localDate: String) -> String {
        guard let date = noon(localDate) else { return "" }
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).weekday(.wide)
        style.timeZone = TimeZone(identifier: "UTC")!
        return date.formatted(style)
    }

    /// «١٣ نوفمبر ٢٠٢٦».
    static func gregorianDate(_ localDate: String) -> String {
        guard let date = noon(localDate) else { return localDate }
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).day().month(.wide).year()
        style.timeZone = TimeZone(identifier: "UTC")!
        return date.formatted(style)
    }

    /// The Hijri day of `localDate` (Umm al-Qura), shifted by the user's offset: its number, «٣ جمادى الآخرة» and
    /// «١٤٤٨ هـ».
    static func hijriDay(_ localDate: String, offset: Int) -> (number: Int, dayMonth: String, year: String) {
        guard let date = noon(localDate) else { return (1, "", "") }
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let shifted = calendar.date(byAdding: .day, value: offset, to: date) ?? date
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG"), calendar: calendar).day().month(.wide)
        style.timeZone = TimeZone(identifier: "UTC")!
        return (calendar.component(.day, from: shifted), shifted.formatted(style),
                ArabicFormat.number(calendar.component(.year, from: shifted)) + " هـ")
    }

    /// The SF Symbol of the Moon on Hijri day `day`: a crescent after the month is sighted, full in its middle,
    /// gone at its end.
    static func moonPhase(hijriDay day: Int) -> String {
        switch day {
        case ...6: "moonphase.waxing.crescent"
        case 7...8: "moonphase.first.quarter"
        case 9...13: "moonphase.waxing.gibbous"
        case 14...16: "moonphase.full.moon"
        case 17...21: "moonphase.waning.gibbous"
        case 22...23: "moonphase.last.quarter"
        case 24...28: "moonphase.waning.crescent"
        default: "moonphase.new.moon"
        }
    }

    /// «السبت ٢٦ سبتمبر».
    static func gregorian(_ localDate: String) -> String {
        guard let date = noon(localDate) else { return localDate }
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).weekday(.wide).day().month(.wide)
        style.timeZone = TimeZone(identifier: "UTC")!
        return date.formatted(style)
    }

    /// «١٤ ربيع الأول ١٤٤٨ هـ» (Umm al-Qura), shifted by the user's offset.
    static func hijri(_ localDate: String, offset: Int) -> String {
        guard let date = noon(localDate) else { return "" }
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let shifted = calendar.date(byAdding: .day, value: offset, to: date) ?? date
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG"), calendar: calendar).day().month(.wide).year()
        style.timeZone = TimeZone(identifier: "UTC")!
        return shifted.formatted(style)
    }

    /// «١:٢٣:٠٥».
    static func remaining(from now: Date, to target: Date) -> String {
        let seconds = max(0, Int(target.timeIntervalSince(now).rounded(.up)))
        let text = String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        return text.map { $0.isASCII && $0.isNumber ? Character(ArabicFormat.number(Int(String($0))!)) : $0 }
            .reduce(into: "") { $0.append($1) }
    }

    /// «٢١٫٤٢، ٣٩٫٨٢».
    static func coordinates(_ latitude: Double, _ longitude: Double) -> String {
        func format(_ value: Double) -> String {
            String(format: "%.2f", value).map { character -> String in
                if character == "." { return "٫" }
                if character == "-" { return "−" }
                return character.isNumber ? ArabicFormat.number(Int(String(character))!) : String(character)
            }.joined()
        }
        return "\(format(latitude))، \(format(longitude))"
    }
}

/// The prayer screens' section and button styles, shared with the calendar's and the qibla's.
extension View {
    /// A section of the screen: a filled card with the content inset from its edges.
    func card(_ palette: Palette) -> some View {
        padding(.horizontal, 10)
            .background(Corner.box.fill(palette.surface))
    }

    /// A button: filled with the accent when `prominent`, outlined otherwise.
    func pill(_ palette: Palette, prominent: Bool) -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? palette.onAccent : palette.textPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Corner.box.fill(prominent ? palette.accent : .clear))
            .overlay {
                if !prominent { Corner.box.strokeBorder(palette.border) }
            }
            .contentShape(Corner.box)
    }
}
