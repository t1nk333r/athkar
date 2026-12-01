import AthkarCore
import SwiftUI

/// «التقويم» in المزيد: a month of days, each with its Hijri day and a dot for each of the morning and evening adhkar
/// and the ruqyah completed that day; a day's prayers are in its VoiceOver value and its sheet. Nothing scores a day,
/// and a day without records looks like any other. Ramadan, the two Eids, the days of Hajj and 1 Muharram are tinted
/// and listed under the month (``HijriOccasion``), and nothing else. A past day opens with the same controls as
/// «اليوم»; days after today are read-only, up to twelve months ahead, and drawn in full in secondary ink.
struct TrackerCalendarView: View {
    let app: AppModel

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The month on screen (`YYYY-MM`), or `nil` for the current one.
    @State private var shownMonth: String?
    @State private var openDay: CalendarDay?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        let today = app.tracker.today
        let current = String(today.prefix(7))
        let month = shownMonth ?? current
        ScrollView {
            VStack(spacing: 10) {
                if let summary = app.tracker.month(month) {
                    VStack(spacing: 4) {
                        header(month, current: current)
                        grid(summary, today: today)
                        legend
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .background(Corner.box.fill(palette.surface))
                    // Seven columns keep two digits apart up to the first accessibility size; past it the month stops
                    // growing, and the occasions and totals below keep following the text size.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    occasions(month)
                    totals(summary.totals)
                } else {
                    header(month, current: current)
                        .padding(8)
                        .background(Corner.box.fill(palette.surface))
                }
            }
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheet(item: $openDay) { day in
            TrackerDaySheet(app: app, date: day.date)
                .environment(\.palette, palette)
        }
    }

    // MARK: Month

    private func header(_ month: String, current: String) -> some View {
        HStack(spacing: 8) {
            monthButton("الشهر السابق", systemImage: "chevron.backward", identifier: "calendar.previous",
                        target: LocalDate.month(-1, from: month))
            VStack(spacing: 2) {
                Text(TrackerText.month(month))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.textPrimary)
                    .accessibilityIdentifier("calendar.month")
                Text(TrackerText.hijriSpan(month, offset: hijriOffset))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .accessibilityIdentifier("calendar.hijri")
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            monthButton("الشهر التالي", systemImage: "chevron.forward", identifier: "calendar.next",
                        target: month < (LocalDate.month(Self.monthsAhead, from: current) ?? current)
                            ? LocalDate.month(1, from: month) : nil)
        }
        .padding(.horizontal, 4)
    }

    /// A round button in a `surfaceRaised` well.
    private func monthButton(_ label: String, systemImage: String, identifier: String,
                             target: String?) -> some View {
        Button {
            if let target { shownMonth = target }
        } label: {
            // At the end of the range the chevron fades in secondary ink, once; the well stays.
            Image(systemName: systemImage)
                .font(.body.weight(.bold))
                .foregroundStyle(target == nil ? palette.textSecondary.opacity(0.45) : palette.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(palette.surfaceRaised))
                .contentShape(Circle())
        }
        .buttonStyle(UndimmedButtonStyle())
        .disabled(target == nil)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    /// How far ahead the calendar goes, so the coming Ramadan and Eids can be seen.
    static let monthsAhead = 12

    private var hijriOffset: Int { app.prayer.settings.hijriOffset }

    private func grid(_ summary: PrayerCalendarMonth, today: String) -> some View {
        // Saturday first: Saturday (7) is column 0, Sunday (1) column 1, … Friday (6) column 6.
        let leading = (summary.days.first?.weekday ?? 7) % 7
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(TrackerText.weekdays, id: \.letter) { weekday in
                Text(weekday.letter)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .accessibilityLabel(weekday.name)
            }
            ForEach(0..<leading, id: \.self) { index in
                Color.clear.frame(height: 1).accessibilityHidden(true).id("blank-\(index)")
            }
            ForEach(summary.days, id: \.date) { day in
                cell(day, isToday: day.date == today)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }

    private func cell(_ day: PrayerDaySummary, isToday: Bool) -> some View {
        Button {
            openDay = CalendarDay(date: day.date)
        } label: {
            CalendarDayCell(day: day, isToday: isToday, hijri: HijriDate.of(day.date, offset: hijriOffset))
        }
        // A day ahead is read-only, drawn in full so the month does not look disabled.
        .buttonStyle(UndimmedButtonStyle())
        .disabled(day.isFuture)
        .accessibilityLabel(PrayerDates.gregorian(day.date) + "، " + TrackerText.hijri(day.date, offset: hijriOffset)
                            + (isToday ? "، اليوم" : ""))
        .accessibilityValue(TrackerText.dayDescription(day))
        .accessibilityIdentifier("calendar.day.\(day.date)")
    }

    /// The dots' key on one line, or one under another where the line does not fit.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { legendItems }
            VStack(alignment: .leading, spacing: 4) { legendItems }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(palette.textSecondary)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("النقاط تحت كل يوم: أذكار الصباح، أذكار المساء، الرقية")
    }

    @ViewBuilder
    private var legendItems: some View {
        legendItem("الصباح", color: palette.markMorning)
        legendItem("المساء", color: palette.markEvening)
        legendItem("الرقية", color: palette.markRuqyah)
    }

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).lineLimit(1)
        }
    }

    /// The month's marked days, or nothing when it has none.
    @ViewBuilder
    private func occasions(_ month: String) -> some View {
        let lines = TrackerText.occasions(month, offset: hijriOffset)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines, id: \.self) { line in
                    Text(line)
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12).padding(.horizontal, 10)
            .background(palette.accentSoft, in: Corner.box)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("calendar.occasions")
        }
    }

    /// «هذا الشهر»: a tile for each total, two to a row, one to a row at the accessibility sizes.
    private func totals(_ totals: PrayerMonthTotals) -> some View {
        let tiles = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top),
                          count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
        return VStack(alignment: .leading, spacing: 8) {
            Text("هذا الشهر")
                .font(.footnote.weight(.bold))
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: tiles, spacing: 8) {
                ForEach(Array(TrackerText.totals(totals).enumerated()), id: \.offset) { _, total in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(total.value)
                            .font(.title.weight(.bold).monospacedDigit())
                            .foregroundStyle(palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(total.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.vertical, 10).padding(.horizontal, 12)
                    .background(Corner.box.fill(palette.surface))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(total.label): \(total.value)")
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calendar.totals")
    }
}

/// A day of the month: its Gregorian number, its Hijri day (or the month's name on its first day) and its marks. Its
/// own view, so its sizes follow the month card's Dynamic Type cap.
private struct CalendarDayCell: View {
    let day: PrayerDaySummary
    let isToday: Bool
    let hijri: HijriDate?

    @Environment(\.palette) private var palette
    /// A day's height: near square at the standard sizes, taller with larger text, never under 44 pt.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 46
    /// The size of `caption2` here, so a month's name shrinks to about 9 pt at most.
    @ScaledMetric(relativeTo: .caption2) private var captionSize: CGFloat = 11

    var body: some View {
        let occasion = hijri.flatMap(HijriOccasion.of)
        // The first day of a Hijri month shows the month's name in place of its number.
        let monthStart = hijri?.day == 1
        let hijriText = hijri.map { monthStart ? TrackerText.hijriMonths[$0.month - 1] : ArabicFormat.number($0.day) }
        VStack(spacing: 1) {
            Text(TrackerText.dayNumber(day.date))
                .font(.body.weight(isToday ? .bold : .semibold))
                .foregroundStyle(isToday ? palette.onAccent : day.isFuture ? palette.textSecondary
                                                                           : palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(hijriText ?? " ")
                .font(.caption2.weight(monthStart ? .bold : .semibold))
                .foregroundStyle(isToday ? palette.onAccent : monthStart ? palette.accentStrong
                                                                         : palette.textSecondary)
                // A two-word name («جمادى الآخرة», «ربيع الأول») takes a line a word, and the row grows for it.
                .lineLimit(monthStart ? 2 : 1)
                .minimumScaleFactor(monthStart ? min(1, 9 / captionSize) : 0.5)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            marks
        }
        .padding(.horizontal, 1)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: max(height, 44))
        .background { fill(occasion: occasion != nil) }
        .contentShape(Corner.inner(gap: 4))
    }

    /// An occasion's tint, and today's `accent` fill; today on an occasion keeps a frame of the tint around its fill.
    private func fill(occasion: Bool) -> some View {
        ZStack {
            if occasion { Corner.inner(gap: 4).fill(palette.accentSoft) }
            if isToday { Corner.inner(gap: occasion ? 7 : 4).fill(palette.accent).padding(occasion ? 3 : 0) }
        }
    }

    /// A dot for each completion, always in the same slot and colour as the legend; an empty slot otherwise, so a day
    /// without it looks like any other. On today's `accent` fill the dots sit on a `surface` pill, where their colours
    /// keep their contrast.
    private var marks: some View {
        let shown = day.morning || day.evening || day.ruqyah
        return HStack(spacing: 2) {
            dot(palette.markMorning, shown: day.morning)
            dot(palette.markEvening, shown: day.evening)
            dot(palette.markRuqyah, shown: day.ruqyah)
        }
        .padding(.horizontal, isToday && shown ? 2 : 0)
        .padding(.vertical, isToday && shown ? 1.5 : 0)
        .background(Capsule().fill(isToday && shown ? palette.surface : Color.clear))
    }

    private func dot(_ color: Color, shown: Bool) -> some View {
        Circle().fill(color).frame(width: 5, height: 5).opacity(shown ? 1 : 0)
    }
}

/// A button drawn as its label, without the plain style's dimming when disabled: a day ahead keeps its secondary ink
/// at full strength. A press still shows.
private struct UndimmedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private struct CalendarDay: Identifiable {
    let date: String
    var id: String { date }
}

/// A day of the calendar: its five prayers with the controls of «اليوم», what was completed that day, and «مسح اليوم»
/// with its confirmation.
struct TrackerDaySheet: View {
    let app: AppModel
    let date: String

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsClear = false

    var body: some View {
        let tracker = app.tracker
        let summary = tracker.month(String(date.prefix(7)))?.days.first { $0.date == date }
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Text(TrackerText.hijri(date, offset: app.prayer.settings.hijriOffset))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.textSecondary)
                        .frame(maxWidth: .infinity)
                    TrackerPrayerList(tracker: tracker, date: date, schedule: app.prayer.schedule(on: date))
                    if let summary {
                        completions(summary)
                    }
                    if summary?.hasPrayerRecords == true, tracker.isEditable(date) {
                        Button(role: .destructive) {
                            confirmsClear = true
                        } label: {
                            Label("مسح اليوم", systemImage: "arrow.counterclockwise")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.textSecondary)
                        .accessibilityIdentifier("calendar.clearDay")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 64)
            }
            .background(palette.background)
            .overlay(alignment: .bottom) {
                TrackerUndoBar(tracker: tracker)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
            }
            .navigationTitle(PrayerDates.gregorian(date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .accessibilityIdentifier("calendar.dayDone")
                }
            }
            .alert("مسح تسجيلات هذا اليوم؟", isPresented: $confirmsClear) {
                Button("مسح", role: .destructive) { tracker.clearDay(date) }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("تعود صلوات هذا اليوم إلى «لم تُسجَّل». لا يتأثر ما أكملته من الأذكار.")
            }
        }
        .onDisappear { tracker.dismissUndo() }
    }

    private func completions(_ day: PrayerDaySummary) -> some View {
        let done = [(day.morning, "أذكار الصباح"), (day.evening, "أذكار المساء"), (day.ruqyah, "الرقية")]
            .filter { $0.0 }.map { $0.1 }
        return Text(done.isEmpty ? "لا تسجيل للأذكار في هذا اليوم"
                                 : "أُكملت في هذا اليوم: " + done.joined(separator: "، "))
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12).padding(.horizontal, 4)
            .card(palette)
            .accessibilityIdentifier("calendar.completions")
    }
}
