import AthkarCore
import SwiftUI

/// The tab bar's tabs, in its right-to-left order (plans/reference-app-adoption.md, slice C).
enum RootTab: String, CaseIterable, Identifiable, Sendable {
    case prayer, adhkar, qibla, ramadan, more

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: "المواقيت"
        case .adhkar: "الأذكار"
        case .qibla: "القبلة"
        case .ramadan: "رمضان"
        case .more: "المزيد"
        }
    }

    var systemImage: String {
        switch self {
        case .prayer: "clock"
        case .adhkar: "text.book.closed"
        case .qibla: "location.north.circle"
        case .ramadan: "moon.stars"
        case .more: "square.grid.2x2"
        }
    }
}

/// The sections of المزيد, in list order. «رمضان» is listed only while its tab is out of season.
enum MoreSection: String, CaseIterable, Identifiable, Sendable {
    case calendar, occasions, ramadan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calendar: "التقويم"
        case .occasions: "المناسبات"
        case .ramadan: "رمضان"
        }
    }

    var systemImage: String {
        switch self {
        case .calendar: "calendar"
        case .occasions: "calendar.badge.clock"
        case .ramadan: "moon.stars"
        }
    }
}

/// The app's root: a standard tab bar over أوقات الصلاة, the adhkar screen (``HomeView``), القبلة, «رمضان» in its
/// season and المزيد. A standard `TabView` and nothing custom, so iOS lays the bar out itself, vertically on the
/// iPhone Duo's inner display (plans/app-store-release.md, slice 6).
struct RootTabView: View {
    let app: AppModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    /// When «رمضان»'s season was last checked. The season changes only with the date, so it is checked again when the
    /// app comes to the front and at iOS's significant time change (midnight, a time zone or clock change), not by a
    /// `TimelineView`: one around the `TabView` kept the main thread busy and the app never went idle (#107).
    @State private var now = Date()

    var body: some View {
        let palette = Palette.resolve(app.settings.colourTheme, colorScheme)
        let ramadanTab = app.showsRamadanTab(at: now)
        Group {
            // Set only on a change: an @Observable property set to its own value still invalidates every view that
            // reads it, and TabView writes its selection back as it updates.
            TabView(selection: Binding(get: { app.shownRootTab }, set: { if app.rootTab != $0 { app.rootTab = $0 } })) {
                TabPage(title: RootTab.prayer.title) {
                    PrayerTimesView(model: app.prayer, reminders: app.reminders, timeLeftStyle: app.timeLeftStyle)
                        .id(app.routesOpened)
                }
                .tabItem { Label(RootTab.prayer.title, systemImage: RootTab.prayer.systemImage) }
                .tag(RootTab.prayer)

                HomeView(app: app)
                    .tabItem { Label(RootTab.adhkar.title, systemImage: RootTab.adhkar.systemImage) }
                    .tag(RootTab.adhkar)

                TabPage(title: RootTab.qibla.title) {
                    QiblaView(prayer: app.prayer, haptics: app.settings.haptics) { app.showPrayerTimes() }
                        .id(app.routesOpened)
                }
                .tabItem { Label(RootTab.qibla.title, systemImage: RootTab.qibla.systemImage) }
                .tag(RootTab.qibla)

                if ramadanTab {
                    TabPage(title: RootTab.ramadan.title) {
                        RamadanView(ramadan: app.ramadan, prayer: app.prayer, reminders: app.reminders)
                            .id(app.routesOpened)
                    }
                    .tabItem { Label(RootTab.ramadan.title, systemImage: RootTab.ramadan.systemImage) }
                    .tag(RootTab.ramadan)
                }

                MoreView(app: app, showsRamadan: !ramadanTab)
                    .tabItem { Label(RootTab.more.title, systemImage: RootTab.more.systemImage) }
                    .tag(RootTab.more)
            }
            .tint(palette.accent)
            // A route (spec/routes.md) opens over whatever was on screen: the other tabs' sheets close with it (the
            // `.id`s above, MoreView), HomeView's in HomeView.
        }
        // «إيقاف» for the whole adhan, over every tab; each sheet shows its own.
        .adhanBar(app.adhan)
        .environment(\.palette, palette)
        .onChange(of: scenePhase) { if scenePhase == .active { now = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            now = Date()
        }
        // On any tab, not only الأذكار.
        .alert("تعذّر الحفظ", isPresented: Binding(get: { app.failure != nil }, set: { if !$0 { app.failure = nil } })) {
            Button("حسنًا", role: .cancel) {}
        } message: {
            Text(app.failure ?? "")
        }
        // «ما الجديد», once after each update with notes. Closing it in any way closes it until the next update, and
        // a route opened over it closes it, as it closes every sheet.
        .sheet(isPresented: Binding(get: { app.showsWhatsNew }, set: { if !$0 { app.closeWhatsNew() } })) {
            WhatsNewView(notes: app.whatsNewNotes)
                .adhanBar(app.adhan)
                .environment(\.palette, palette)
        }
        .onChange(of: app.routesOpened) { if app.showsWhatsNew { app.closeWhatsNew() } }
    }
}

/// A tab other than الأذكار: its title, then its content, on the page's background with HomeView's margins.
private struct TabPage<Content: View>: View {
    let title: String
    var back: (() -> Void)?
    let content: Content

    @Environment(\.palette) private var palette

    init(title: String, back: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.back = back
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let back {
                    Button(action: back) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.backward").font(.body.weight(.semibold))
                            Text(title).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(palette.textPrimary)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("رجوع إلى المزيد")
                    .accessibilityValue(title)
                    .accessibilityIdentifier("header.back")
                } else {
                    Text(title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(minHeight: 44)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("page.title")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
            content
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 13)
        .padding(.top, 4)
        .background(palette.background.ignoresSafeArea())
    }
}

/// المزيد: «التقويم», «المناسبات», «رمضان» out of season, and الإعدادات.
private struct MoreView: View {
    let app: AppModel
    let showsRamadan: Bool

    @Environment(\.palette) private var palette
    @State private var showsSettings = false

    var body: some View {
        Group {
            switch app.moreSection {
            case .calendar?:
                TabPage(title: MoreSection.calendar.title, back: back) { TrackerCalendarView(app: app) }
            case .occasions?:
                TabPage(title: MoreSection.occasions.title, back: back) { OccasionsView(app: app) }
            case .ramadan?:
                TabPage(title: MoreSection.ramadan.title, back: back) {
                    RamadanView(ramadan: app.ramadan, prayer: app.prayer, reminders: app.reminders)
                }
            case nil:
                TabPage(title: RootTab.more.title) { list }
            }
        }
        // A route closes the sheets of المزيد's sections by rebuilding them, and الإعدادات below.
        .id(app.routesOpened)
        .sheet(isPresented: $showsSettings) {
            SettingsView(app: app)
                .adhanBar(app.adhan)
                .environment(\.palette, palette)
        }
        .onChange(of: app.routesOpened) { showsSettings = false }
    }

    private func back() {
        app.moreSection = nil
    }

    private var sections: [MoreSection] {
        MoreSection.allCases.filter { $0 != .ramadan || showsRamadan }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(sections) { section in
                    row(section.title, systemImage: section.systemImage, id: "more.\(section.rawValue)") {
                        app.ensureCurrentDay()
                        app.moreSection = section
                    }
                    Rule()
                }
                row("الإعدادات", systemImage: "slider.horizontal.3", id: "more.settings") {
                    showsSettings = true
                }
            }
            .padding(.horizontal, 12)
            .background(Corner.box.fill(palette.surface))
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func row(_ title: String, systemImage: String, id: String, action: @escaping () -> Void) -> some View {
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
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// «المناسبات»: the days the calendar marks (``HijriOccasion``), each once by its next first day, with how far away it
/// is, by the Hijri date the app shows.
struct OccasionsView: View {
    let app: AppModel

    @Environment(\.palette) private var palette

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let today = app.calendar.today
            let list = UpcomingOccasion.upcoming(from: today, offset: app.prayer.settings.hijriOffset)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.occasion) { index, item in
                        if index > 0 { Rule() }
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.occasion.title)
                                    .font(.body.weight(.bold))
                                    .foregroundStyle(palette.textPrimary)
                                Text(PrayerDates.gregorian(item.localDate) + " · "
                                     + PrayerDates.hijri(item.localDate, offset: app.prayer.settings.hijriOffset))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(Self.away(item.daysAway))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(item.daysAway == 0 ? palette.accentStrong : palette.textPrimary)
                        }
                        .padding(.vertical, 10)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("occasion.\(item.occasion.rawValue)")
                    }
                }
                .padding(.horizontal, 12)
                .background(Corner.box.fill(palette.surface))
                .padding(.top, 8)
                Text("بحسب التاريخ الهجري المعروض في التطبيق (تقويم أم القرى مع تعديلك). قد تختلف بداية الأشهر برؤية الهلال.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// «اليوم», «غدًا», «بعد ٣ أيام», «بعد ٤٠ يومًا».
    static func away(_ days: Int) -> String {
        switch days {
        case 0: "اليوم"
        case 1: "غدًا"
        case 2: "بعد يومين"
        case 3...10: "بعد \(ArabicFormat.number(days)) أيام"
        default: "بعد \(ArabicFormat.number(days)) يومًا"
        }
    }
}
