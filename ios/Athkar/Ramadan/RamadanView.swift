import AthkarCore
import SwiftUI

/// «رمضان», a tab in its season and in المزيد otherwise (plans/reference-app-adoption.md, slice D): the iftar, suhoor
/// and Eid reminders with today's time for each, «أيام القضاء» with buttons to add a fast owed or mark one made up, and
/// Isha in Ramadan.
struct RamadanView: View {
    let ramadan: RamadanModel
    let prayer: PrayerTimesModel
    let reminders: ReminderModel

    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                header("تنبيهات رمضان")
                TimelineView(.everyMinute) { context in
                    reminderRows(now: context.date)
                }
                Text(remindersNote)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("ramadan.remindersNote")
                header("الصيام")
                qada
                header("وقت العشاء في رمضان")
                ishaChoices
                Text("تؤخّر بعض المساجد صلاة العشاء في رمضان مراعاةً للمصلين. اختر ما يوافق مسجدك، فيتغير وقت العشاء في أيام رمضان وحدها، ويعود كما كان بعدها.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .padding(.horizontal, 4)
            }
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task { await reminders.refreshAuthorization() }
    }

    private func header(_ title: String) -> some View {
        SectionTitle(title)
            .padding(.top, 10)
            .padding(.horizontal, 4)
    }

    // MARK: Reminders

    private func reminderRows(now: Date) -> some View {
        let today = prayer.schedule(dayOffset: 0, now: now)
        return VStack(spacing: 0) {
            ForEach(Array(RamadanReminders.Kind.allCases.enumerated()), id: \.element) { index, kind in
                if index > 0 { Rule() }
                reminderRow(kind, today: today)
            }
        }
        .padding(.horizontal, 4)
        .card(palette)
    }

    /// Today's time only on a day the reminder fires; otherwise only when it fires.
    private func reminderRow(_ kind: RamadanReminders.Kind, today: PrayerSchedule?) -> some View {
        let fires = today.flatMap { HijriDate.of($0.localDate, offset: prayer.settings.hijriOffset) }
            .map(kind.applies(on:)) ?? false
        let at = fires ? today?[kind.base].map { $0.addingTimeInterval(-TimeInterval(kind.minutesBefore * 60)) } : nil
        let lead = RamadanText.lead(kind)
        return Toggle(isOn: Binding(get: { ramadan.reminders[kind] },
                                    set: { on in Task { await ramadan.setReminder(kind, enabled: on) } })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(RamadanText.title(kind))
                    .font(.body.weight(.bold))
                    .foregroundStyle(palette.textPrimary)
                Text(at.map { "\(lead) | \(ArabicFormat.time($0, in: prayer.zone))" } ?? lead)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .tint(palette.accentStrong)
        .padding(.vertical, 10)
        .accessibilityIdentifier("ramadan.reminder.\(kind.rawValue)")
    }

    private var remindersNote: String {
        var note = "يعمل منبها الإفطار والسحور في أيام رمضان، ومنبه العيد صباح عيد الفطر وعيد الأضحى، بحسب التاريخ الهجري المعروض في التطبيق."
        if prayer.location == nil {
            note += " حدّد موقعك في «أوقات الصلاة» لحساب المواعيد."
        } else if reminders.authorization == .denied, ramadan.reminders.anyEnabled {
            note += " الإشعارات متوقفة لهذا التطبيق في إعدادات النظام."
        }
        return note
    }

    // MARK: Qada

    private var qada: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("أيام القضاء")
                    .font(.title3.weight(.bold))
                Text("عدد الأيام التي أفطرت فيها وعليك قضاؤها")
                    .font(.caption.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    qadaButton("قضيت يومًا", systemImage: "minus", delta: -1, id: "ramadan.qada.minus")
                        .disabled(ramadan.qadaOwed == RamadanReminders.qadaRange.lowerBound)
                    qadaButton("أضف يومًا", systemImage: "plus", delta: 1, id: "ramadan.qada.plus")
                        .disabled(ramadan.qadaOwed == RamadanReminders.qadaRange.upperBound)
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(palette.onAccent.opacity(0.6)).frame(width: 1).accessibilityHidden(true)
            Text(ArabicFormat.number(ramadan.qadaOwed))
                .font(.system(size: 44, weight: .bold).monospacedDigit())
                .frame(minWidth: 64)
                .accessibilityIdentifier("ramadan.qada.count")
        }
        .foregroundStyle(palette.onAccent)
        .padding(16)
        .background(Corner.box.fill(LinearGradient(colors: [palette.accent, palette.accent.mixed(0.6, with: .black)],
                                                   startPoint: .top, endPoint: .bottom)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("أيام القضاء: \(ArabicFormat.number(ramadan.qadaOwed))")
    }

    private func qadaButton(_ title: String, systemImage: String, delta: Int, id: String) -> some View {
        Button {
            ramadan.changeQada(by: delta)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .overlay(Corner.box.strokeBorder(palette.onAccent.opacity(0.7)))
                .contentShape(Corner.box)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: Isha

    private var ishaChoices: some View {
        VStack(spacing: 0) {
            ForEach(Array(RamadanIsha.allCases.enumerated()), id: \.element) { index, choice in
                if index > 0 { Rule() }
                Button {
                    prayer.setRamadanIsha(choice)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(RamadanText.ramadanIsha(choice))
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.textPrimary)
                            if let detail = RamadanText.ramadanIshaDetail(choice, method: prayer.settings.method) {
                                Text(detail)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if prayer.settings.ramadanIsha == choice {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.bold))
                                .foregroundStyle(palette.accentStrong)
                        }
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(prayer.settings.ramadanIsha == choice ? .isSelected : [])
                .accessibilityIdentifier("ramadan.isha.\(choice.rawValue)")
            }
        }
        .padding(.horizontal, 4)
        .card(palette)
    }
}
