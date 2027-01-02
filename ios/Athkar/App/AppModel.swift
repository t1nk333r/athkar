import AthkarCore
import Foundation
import Observation

/// The running app: database, bundled content, settings and the decks, plus the day they belong to.
@MainActor
@Observable
final class AppModel {
    let settings: SettingsModel
    let adhkar: AdhkarSessionModel
    let morning: AdhkarDeckModel
    let evening: AdhkarDeckModel
    let ruqyah: RuqyahDeckModel
    let suwar: SuwarDeckModel
    /// «أذكار النوم».
    let sleep: ReadingDeckModel
    /// «الصلاة على النبي ﷺ».
    let salawat: ReadingDeckModel
    /// «أذكار الاستيقاظ».
    let waking: ReadingDeckModel
    /// «أذكار بعد الصلاة».
    let afterPrayer: AfterPrayerDeckModel
    /// The reference groups, by deck.
    let occasions: [DeckID: OccasionDeckModel]
    let tasbih: TasbihModel
    let prayer: PrayerTimesModel
    let reminders: ReminderModel
    /// «الأذان كاملًا»: the whole adhan, played for its reminder (``playAdhan(for:from:)``).
    let adhan: AdhanPlayer
    /// «التقويم».
    let calendar: CalendarModel
    let ramadan: RamadanModel
    /// The bundled packs and their versions (`manifest.json`), for the diagnostics screen.
    let contentVersions: [(pack: String, version: String)]
    /// The tab of the tab bar on screen (plans/reference-app-adoption.md, slice C). The last one used is kept in
    /// `flags`; the first launch opens الأذكار.
    var rootTab: RootTab {
        didSet { if rootTab != oldValue { flags.set(rootTab.rawValue, forKey: Self.rootTabKey) } }
    }
    /// The section open in المزيد, or `nil` for its list.
    var moreSection: MoreSection?
    /// The الأذكار tab's switch: الصباح, المساء or أخرى. The app opens on the period of the time of day
    /// (``turnToCurrentPeriod(now:)``).
    var tab: HomeTab = .morning
    /// The section open in the أخرى tab, or `nil` for its list.
    var otherSection: OtherSection? {
        didSet { if otherSection == .afterPrayer, oldValue != .afterPrayer { followPrayer() } }
    }
    /// The deck on screen, or the one the أخرى tab's colours follow while its list shows. Setting it opens the deck.
    var selection: DeckID {
        get {
            switch tab {
            case .morning: .morning
            case .evening: .evening
            case .other: otherSection?.deck ?? .ruqyah
            }
        }
        set {
            switch newValue {
            case .morning:
                tab = .morning
                lastPeriod = .morning
            case .evening:
                tab = .evening
                lastPeriod = .evening
            case .ruqyah:
                tab = .other
                otherSection = .ruqyah
            case .suwar:
                tab = .other
                otherSection = .suwar
            case .sleep:
                tab = .other
                otherSection = .sleep
            case .salawat:
                tab = .other
                otherSection = .salawat
            case .afterPrayer:
                tab = .other
                otherSection = .afterPrayer
            case .waking:
                tab = .other
                otherSection = .waking
            case .prayer, .travel, .daily, .hardship, .people, .remembrance, .quran, .duas, .healing:
                tab = .other
                otherSection = OtherSection(rawValue: newValue.rawValue)
            }
        }
    }
    /// The أخرى tab is showing its list of sections.
    var showsOtherList: Bool { tab == .other && otherSection == nil }
    /// How the أخرى list lays out its sections, chosen in its «⋯» menu. Kept in `flags` on this device: a backup
    /// leaves it out.
    var otherLayout: OtherLayout {
        didSet { flags.set(otherLayout.rawValue, forKey: Self.otherLayoutKey) }
    }
    /// How a tap on a time still to come in «أوقات الصلاة» shows the time left to it, chosen in الإعدادات. Kept in
    /// `flags` on this device, as ``otherLayout``: a backup leaves it out.
    var timeLeftStyle: TimeLeftStyle {
        didSet { flags.set(timeLeftStyle.rawValue, forKey: Self.timeLeftStyleKey) }
    }
    /// A deck is on screen (not the أخرى list, nor «مسبحة»).
    var showsDeck: Bool { tab != .other || otherSection?.deck != nil }
    /// «مسبحة» is on screen.
    var showsTasbih: Bool { tab == .other && otherSection == .tasbih }
    /// What «⋯»'s «إعادة» resets: the deck or «مسبحة» on screen, or nothing elsewhere.
    var resettable: (any ResettableSection)? {
        if showsTasbih { return tasbih }
        return showsDeck ? deck(selection) : nil
    }
    /// The adhkar period last on screen (`activePeriod`): long-order keeps its current card.
    private(set) var lastPeriod: Period = .morning
    /// Set when a database write fails; the screen shows it once.
    var failure: String?
    /// A file shared to the app or opened in it, waiting for «استيراد من تطبيق الويب» to show it (`nil` data: the
    /// file could not be read).
    var pendingTransferFile: PendingTransferFile?
    /// Counts the routes opened (``open(_:)-(AppRoute)``): the home screen closes its sheets when it changes, so the
    /// opened place is what shows.
    private(set) var routesOpened = 0
    /// «استيراد من تطبيق الويب» offered on the أخرى list: on a fresh install with no user data, until it is used or
    /// closed (spec/routes.md "First launch").
    private(set) var offersWebImport: Bool
    /// «ما الجديد» (``WhatsNewView``) shows over the app: once after each update to a version with notes, until it is
    /// closed. A fresh install never shows it.
    private(set) var showsWhatsNew: Bool
    /// What «ما الجديد» lists: this version's notes (``WhatsNew``).
    let whatsNewNotes: [String]

    @ObservationIgnored private let database: AppDatabase
    @ObservationIgnored private let transferImporter: TransferImporter
    @ObservationIgnored private let backupImporter: BackupImporter
    @ObservationIgnored private let flags: UserDefaults
    /// The day and period the الأذكار tab last followed.
    @ObservationIgnored private var followedTurn: AdhkarTurn?
    /// ``routesOpened`` when the app last went to the background; `nil` once it is back.
    @ObservationIgnored private var routesWhenLeft: Int? = 0

    /// A day and its adhkar period, by the prayer times.
    private struct AdhkarTurn: Equatable {
        var date: String
        var period: Period
    }

    /// - Parameters:
    ///   - notifications: the reminders' notification centre; iOS's own unless a test supplies one.
    ///   - reminderClock: the reminders' clock, which a test may fix.
    ///   - diagnosticsStore: where the reminder diagnostics' times are kept; `UserDefaults` unless a test supplies one.
    ///   - widget: where the lock-screen widget's times go; the keychain unless a test supplies a recorder.
    ///   - adhanAudio: what plays the whole adhan; AVFoundation unless a test supplies a recorder.
    ///   - flags: where the app's own flags are kept (the import offer, the أخرى layout); `UserDefaults.standard`
    ///     unless a test supplies one.
    ///   - openedAt: the time of day whose adhkar period the app opens on.
    init(database: AppDatabase, content: BundledContent, today: String,
         notifications: (any ReminderNotificationCenter)? = nil,
         reminderClock: @escaping () -> Date = { Date() },
         diagnosticsStore: (any ReminderDiagnosticsStore)? = nil,
         widget: (any PrayerWidgetPublisher)? = nil,
         adhanAudio: (any AdhanAudio)? = nil,
         flags: UserDefaults = .standard,
         openedAt: Date = Date()) throws {
        self.database = database
        self.flags = flags
        var reportFailure: (any Error) -> Void = { _ in }
        let report: (any Error) -> Void = { reportFailure($0) }
        settings = try SettingsModel(repository: database.settings, report: report)
        let adhkar = try AdhkarSessionModel(database: database, content: content,
                                            longAdhkarLast: settings.longOrder == .last, today: today, report: report)
        self.adhkar = adhkar
        morning = AdhkarDeckModel(period: .morning, session: adhkar)
        evening = AdhkarDeckModel(period: .evening, session: adhkar)
        ruqyah = try RuqyahDeckModel(database: database, content: content, today: today, report: report)
        suwar = try SuwarDeckModel(database: database, content: content, today: today, report: report)
        sleep = try ReadingDeckModel(.sleep, database: database, content: content, today: today, report: report)
        salawat = try ReadingDeckModel(.salawat, database: database, content: content, today: today, report: report)
        waking = try ReadingDeckModel(.waking, database: database, content: content, today: today, report: report)
        occasions = Dictionary(uniqueKeysWithValues: DeckID.references.compactMap { id in
            content.occasions.groups.first { $0.id == id.rawValue }.map {
                (id, OccasionDeckModel(id, group: $0, basmala: content.suwar.basmala))
            }
        })
        tasbih = try TasbihModel(database: database, today: today, report: report)
        let prayer = try PrayerTimesModel(database: database, widget: widget ?? KeychainPrayerWidget(),
                                          widgetAdhkar: { adhkar.widgetProgress }, report: report)
        self.prayer = prayer
        // Its day starts at Fajr, so it needs the prayer times.
        let afterPrayerDay = AfterPrayer.day(at: openedAt, in: .current) { prayer.schedule(on: $0) }
        afterPrayer = try AfterPrayerDeckModel(database: database, content: content, today: afterPrayerDay,
                                               report: report)
        // The calendar's dates are the prayer times' dates.
        calendar = CalendarModel(repository: database.prayerRecords, report: report,
                                 clock: { (Self.now(), prayer.zone) })
        ramadan = try RamadanModel(repository: database.settings, report: report)
        reminders = try ReminderModel(repository: database.reminders, report: report,
                                      center: notifications ?? UserNotificationCenterAdapter(), clock: reminderClock,
                                      diagnosticsStore: diagnosticsStore ?? UserDefaultsDiagnosticsStore())
        adhan = AdhanPlayer(audio: adhanAudio ?? SystemAdhanAudio())
        contentVersions = content.manifest.packs.map { (pack: $0.key, version: $0.value.version) }
            .sorted { $0.pack < $1.pack }
        transferImporter = TransferImporter(
            database: database, collections: content.packs.adhkar,
            suwar: content.suwar.suwar.map { SuwarOutline(id: $0.id, name: $0.surah, pageIDs: $0.pages.map(\.id)) })
        backupImporter = BackupImporter(database: database, content: content.packs)
        // An earlier launch closed the import offer, or this one finds data: the app was used before this update.
        let usedBefore = try flags.bool(forKey: Self.importOfferClosedKey) || database.hasUserData()
        // Offered once: a launch that finds user data closes the offer for good.
        if usedBefore {
            flags.set(true, forKey: Self.importOfferClosedKey)
        }
        offersWebImport = !flags.bool(forKey: Self.importOfferClosedKey)
        // «ما الجديد» once to someone updating to a version with notes; a fresh install starts with it seen.
        let notes = WhatsNew.bundledNotes()
        whatsNewNotes = notes
        if flags.string(forKey: Self.whatsNewSeenKey) == Self.whatsNewRelease || notes.isEmpty {
            showsWhatsNew = false
        } else if usedBefore {
            showsWhatsNew = true
        } else {
            flags.set(Self.whatsNewRelease, forKey: Self.whatsNewSeenKey)
            showsWhatsNew = false
        }
        otherLayout = flags.string(forKey: Self.otherLayoutKey).flatMap(OtherLayout.init(rawValue:)) ?? .list
        timeLeftStyle = flags.string(forKey: Self.timeLeftStyleKey).flatMap(TimeLeftStyle.init(rawValue:)) ?? .inline
        rootTab = flags.string(forKey: Self.rootTabKey).flatMap(RootTab.init(rawValue:)) ?? .adhkar
        applyAdvanceUnfinished()
        reportFailure = { [weak self] error in
            self?.failure = "تعذّر حفظ التغيير على هذا الجهاز. (\(error.localizedDescription))"
        }
        reminders.inputs = { [weak self] now in
            guard let self else { return nil }
            ensureCurrentDay(now: now)
            let prayer = prayer
            let zone = prayer.zone
            // Completion counts only for the planner's own date, in its zone at the pass's instant.
            let today = SessionCalendar.localDate(of: now, in: zone)
            return ReminderModel.PlanInputs(
                zone: zone,
                schedule: { date in prayer.schedule(on: date) },
                completeToday: adhkar.completedPeriods(on: today),
                ramadan: ramadan.reminders,
                hijriOffset: prayer.settings.hijriOffset,
                exits: prayer.exitReminders,
                asrSchool: prayer.settings.asrSchool,
                adhanSound: prayer.adhanSound,
                followUps: prayer.adhkarFollowUps,
                prayerAlarm: prayer.prayerAlarm)
        }
        reminders.nextActivityEnd = { prayer.heldActivities.first?.end }
        // A Ramadan reminder turned on asks for permission, as a rule does; any change replans.
        ramadan.didChangeReminders = { [weak self] enabled in
            guard let self else { return }
            if enabled { await reminders.requestPermission() }
            reminders.replan()
        }
        followPeriod(at: openedAt)
    }

    /// A tapped reminder: an adhkar reminder opens its deck (its route), a prayer reminder the المواقيت tab, a Ramadan
    /// reminder رمضان. A reminder at the adhan with «الأذان كاملًا», delivered at `deliveredAt`, plays the whole adhan
    /// too while it is recent: from where the notification's takbeer has reached, or from the beginning after it.
    func open(_ payload: ReminderPayload, deliveredAt: Date? = nil, openedAt: Date = Date()) {
        if let deliveredAt, let offset = AdhanSound.startOffset(deliveredAt: deliveredAt, openedAt: openedAt) {
            playAdhan(for: payload, from: offset)
        }
        if let route = AppRoute(reminder: payload) {
            open(route)
        } else if payload.isPrayer || payload.isExit {
            routesOpened += 1
            rootTab = .prayer
        } else if payload.isRamadan {
            routesOpened += 1
            showRamadan()
        }
    }

    /// Plays the whole adhan, `offset` seconds in, for a reminder planned with «الأذان كاملًا»
    /// (``ReminderPayload/playsAdhan``), unless the choice has changed since. Returns whether it plays.
    @discardableResult
    func playAdhan(for payload: ReminderPayload, from offset: TimeInterval = 0) -> Bool {
        guard payload.playsAdhan, prayer.adhanSound == .full else { return false }
        adhan.play(from: offset)
        return adhan.isPlaying
    }

    /// The one router (spec/routes.md): a URL, a quick action or an adhkar reminder opens its place, a deck in the
    /// الأذكار tab or أوقات الصلاة in its tab, over whatever sheet was showing.
    func open(_ route: AppRoute) {
        routesOpened += 1
        if let deck = route.deck {
            showDeck(deck)
        } else {
            showPrayerTimes()
        }
    }

    /// A URL opened in the app: a backup or transfer file goes to «استيراد من تطبيق الويب», an `athkar://` URL to its
    /// route. Returns whether the URL was one of them.
    @discardableResult
    func open(url: URL) -> Bool {
        if url.isFileURL {
            openTransferFile(url)
            return true
        }
        guard let route = AppRoute(url: url) else { return false }
        open(route)
        return true
    }

    /// Opens the on-disk database (Application Support), loads the bundled packs and records their versions.
    /// In Debug builds `--reset-data` starts from an empty database (UI tests); Release builds ignore it.
    static func launch(arguments: [String] = ProcessInfo.processInfo.arguments) throws -> AppModel {
        let directory = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Athkar", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("athkar.sqlite")
        #if DEBUG
        if arguments.contains("--reset-data") {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
            UserDefaults.standard.removeObject(forKey: importOfferClosedKey)
            UserDefaults.standard.removeObject(forKey: otherLayoutKey)
            UserDefaults.standard.removeObject(forKey: timeLeftStyleKey)
            UserDefaults.standard.removeObject(forKey: rootTabKey)
            UserDefaults.standard.removeObject(forKey: whatsNewSeenKey)
        }
        #endif
        let database = try AppDatabase.onDisk(at: url)
        let content = try BundledContent.load()
        try BundledContent.recordInstalls(manifest: content.manifest, in: database)
        let app = try AppModel(database: database, content: content, today: Self.today(), openedAt: Self.now())
        if TestHooks.hidesImportOffer(arguments: arguments) { app.closeImportOffer() }
        if TestHooks.showsWhatsNew { app.showWhatsNew() }
        return app
    }

    /// The bundled packs' installed versions (`content_installs`), for «حول التطبيق»; none when they cannot be read.
    func contentInstalls() -> [ContentInstall] {
        (try? database.contentInstalls.installs()) ?? []
    }

    func deck(_ id: DeckID) -> any DeckModel {
        switch id {
        case .morning: morning
        case .evening: evening
        case .ruqyah: ruqyah
        case .suwar: suwar
        case .sleep: sleep
        case .salawat: salawat
        case .afterPrayer: afterPrayer
        case .waking: waking
        // `BundledContent.validate()` has checked that every group is there.
        case .prayer, .travel, .daily, .hardship, .people, .remembrance, .quran, .duas, .healing: occasions[id]!
        }
    }

    // MARK: Tabs

    /// Whether the tab bar shows رمضان: from 1 Sha'ban to the end of Shawwal by the Hijri date the app shows. Outside
    /// that window «رمضان» is in المزيد.
    func showsRamadanTab(at now: Date = Date()) -> Bool {
        let today = SessionCalendar.localDate(of: now, in: prayer.zone)
        guard let date = HijriDate.of(today, offset: prayer.settings.hijriOffset) else { return false }
        return (8...10).contains(date.month)
    }

    /// The tab the bar selects: the kept one, or الأذكار when it is رمضان out of season.
    var shownRootTab: RootTab {
        rootTab == .ramadan && !showsRamadanTab() ? .adhkar : rootTab
    }

    /// The app went to the background: ``turnToCurrentPeriod(now:)`` applies when it is back.
    func didEnterBackground() {
        routesWhenLeft = routesOpened
    }

    /// Back from the background, the الأذكار tab turns to the period of the time of day (spec/routes.md "Opening the
    /// app"): when the day or the period has changed since the tab last followed it, or when the deck on screen is
    /// already complete. A deck still being read otherwise stays, and so do أخرى and the place a route opened in
    /// الأذكار. A route to another tab (أوقات الصلاة, from a widget or an adhan's notification) chose no deck, so the
    /// one behind it turns.
    func turnToCurrentPeriod(now: Date = AppModel.now()) {
        guard let routesBefore = routesWhenLeft else { return }
        routesWhenLeft = nil
        if tab == .other, otherSection == .afterPrayer { followPrayer(at: now) }
        let turn = adhkarTurn(at: now)
        let changed = turn != followedTurn
        followedTurn = turn
        let routeChoseDeck = routesBefore != routesOpened && rootTab == .adhkar
        guard !routeChoseDeck, tab != .other, changed || deck(selection).isComplete else { return }
        show(turn.period)
    }

    /// A tab chosen in the tab bar. الأذكار, opened from another tab, turns to the period of the time of day when it has
    /// changed since the tab last followed it: Asr may have come while the app was open on أوقات الصلاة.
    func chooseRootTab(_ chosen: RootTab, now: Date = AppModel.now()) {
        // Set only on a change: an @Observable property set to its own value still invalidates every view that reads
        // it, and TabView writes its selection back as it updates.
        guard rootTab != chosen else { return }
        rootTab = chosen
        guard chosen == .adhkar else { return }
        let turn = adhkarTurn(at: now)
        guard turn != followedTurn else { return }
        followedTurn = turn
        if tab != .other { show(turn.period) }
    }

    /// «أذكار بعد الصلاة» turns to the prayer whose time `now` is in, on opening it and on returning to the app.
    private func followPrayer(at now: Date = AppModel.now()) {
        ensureCurrentDay()
        afterPrayer.follow(AfterPrayer.current(at: now, in: prayer.zone) { prayer.schedule(on: $0) })
    }

    /// Opens the deck of `now`'s period.
    private func followPeriod(at now: Date) {
        let turn = adhkarTurn(at: now)
        followedTurn = turn
        show(turn.period)
    }

    private func show(_ period: Period) {
        selection = period == .morning ? .morning : .evening
    }

    private func adhkarTurn(at now: Date) -> AdhkarTurn {
        AdhkarTurn(date: SessionCalendar.localDate(of: now, in: prayer.zone),
                   period: TestHooks.period ?? prayer.adhkarPeriod(at: now))
    }

    /// أوقات الصلاة, in its tab.
    func showPrayerTimes() {
        rootTab = .prayer
    }

    /// «رمضان»: its tab in season, otherwise its row in المزيد.
    func showRamadan(at now: Date = Date()) {
        if showsRamadanTab(at: now) {
            rootTab = .ramadan
        } else {
            rootTab = .more
            moreSection = .ramadan
        }
    }

    /// A deck, in the الأذكار tab.
    func showDeck(_ deck: DeckID) {
        rootTab = .adhkar
        selection = deck
    }

    /// «التقويم», in المزيد.
    func showCalendar() {
        rootTab = .more
        moreSection = .calendar
    }

    /// «ليلة الجمعة» or «يوم الجمعة» at `now`, on the prayer times' Maghrib and Fajr (spec/night/night.md): the salawat
    /// opening card's pill and its أخرى line.
    func fridayPhase(at now: Date = Date()) -> FridayPhase? {
        FridayPhase.at(now, in: prayer.zone) { prayer.nightTimes(on: $0) }
    }

    /// The day rollover (`ensureCurrentDay`): run on `NSCalendarDayChanged`, on returning to the foreground, and
    /// before counting a tap. Returns whether any deck's day changed or still cannot be read.
    @discardableResult
    func ensureCurrentDay() -> Bool {
        ensureCurrentDay(now: Date())
    }

    /// The day rollover at `now`: a reminder pass rolls at its own planning instant.
    @discardableResult
    func ensureCurrentDay(now: Date) -> Bool {
        !roll(at: now).isEmpty
    }

    /// `DeckView`'s gate: the same rollover, answering only for `deck`'s own session, so a day the other session
    /// cannot read leaves this deck working.
    @discardableResult
    func ensureCurrentDay(for deck: DeckID) -> Bool {
        roll(at: Date()).contains(deck)
    }

    /// «مسبحة»'s gate: the same rollover, answering whether the counter shows today. Unlike a deck's, a change made as
    /// the day turns applies to the new day (`addTasbihCount` counts after `ensureCurrentDay`); only a day that cannot
    /// be read drops it.
    func ensureTasbihDay() -> Bool {
        let today = Self.today()
        roll(at: Date())
        return tasbih.date == today
    }

    private var rollover: DayRollover {
        DayRollover(adhkar: adhkar, ruqyah: ruqyah, suwar: suwar, sleep: sleep, salawat: salawat, waking: waking,
                    afterPrayer: afterPrayer, tasbih: tasbih)
    }

    /// Rolls every deck to `now`'s day, and «أذكار بعد الصلاة» to its own, which starts at Fajr.
    @discardableResult
    private func roll(at now: Date) -> Set<DeckID> {
        let day = AfterPrayer.day(at: Self.now(now), in: .current, shown: afterPrayer.date) { prayer.schedule(on: $0) }
        return rollover.roll(to: Self.today(now: now), afterPrayerDay: day)
    }

    /// The settings toggle «تأخير الأذكار الطويلة». The decks are reordered only once the choice is saved.
    func setLongOrder(_ enabled: Bool) {
        guard settings.setLongOrder(enabled ? .last : .original) else { return }
        adhkar.applyLongOrder(enabled, active: lastPeriod)
    }

    /// The settings toggle «التنقل دون إكمال العدد». Every deck's forward lock follows the choice once it is saved.
    func setAdvanceUnfinished(_ enabled: Bool) {
        guard settings.setAdvanceUnfinished(enabled) else { return }
        applyAdvanceUnfinished()
    }

    /// Hands the saved «التنقل دون إكمال العدد» to every deck.
    private func applyAdvanceUnfinished() {
        let enabled = settings.advanceUnfinished
        for id in DeckID.allCases {
            let model = deck(id)
            model.advancesUnfinished = enabled
        }
    }

    /// The one-time question «تأجيل الأذكار الطويلة؟». The answer and the order are saved together, then applied; a
    /// failed save leaves the decks as they are and the question unanswered.
    func answerLongOrderPrompt(moveLongLast: Bool) {
        guard settings.answerLongOrderPrompt(moveLongLast ? .last : .original) else { return }
        adhkar.applyLongOrder(moveLongLast, active: lastPeriod)
    }

    // MARK: Transfer import

    /// «استيراد من تطبيق الويب» (NATIVE_APP_PLAN.md §6.4): codes are planned for today after the day rollover, and a
    /// confirmed import is shown at once in every section it touched.
    func makeTransferImport() -> TransferImportModel {
        closeImportOffer()
        return TransferImportModel(importer: transferImporter, backupImporter: backupImporter, today: { [weak self] in
            self?.ensureCurrentDay()
            return Self.today()
        }, applied: { [weak self] in self?.reloadAll() })
    }

    /// The offer on the أخرى list is used or closed: it does not come back.
    func closeImportOffer() {
        flags.set(true, forKey: Self.importOfferClosedKey)
        offersWebImport = false
    }

    /// Closes «ما الجديد» for good, by «تم», a swipe or a route opened over it.
    func closeWhatsNew() {
        flags.set(Self.whatsNewRelease, forKey: Self.whatsNewSeenKey)
        showsWhatsNew = false
    }

    /// Shows «ما الجديد» again, as after an update (UI tests).
    func showWhatsNew() {
        showsWhatsNew = true
    }

    static let importOfferClosedKey = "onboarding.webImportOfferClosed"
    static let otherLayoutKey = "display.otherLayout"
    static let timeLeftStyleKey = "display.timeLeftStyle"
    static let rootTabKey = "display.rootTab"
    /// The «ما الجديد» last closed, by ``whatsNewRelease``. 1.21 to 1.26 stored `widgets`, for the widgets' notes.
    static let whatsNewSeenKey = "onboarding.whatsNewSeen"
    /// The version «ما الجديد» is for: the app's own, so each update with notes shows it once more.
    static var whatsNewRelease: String { WhatsNew.release }

    /// Reads back everything from the tables, after an import or «حذف كل البيانات»: settings (the long-adhkar order
    /// included), the sessions of the day on screen, the calendar, the location and prayer calculation, and the
    /// reminder rules, which are then replanned.
    private func reloadAll() {
        settings.reload()
        applyAdvanceUnfinished()
        adhkar.reload(longAdhkarLast: settings.longOrder == .last)
        ruqyah.reload()
        suwar.reload()
        sleep.reload()
        salawat.reload()
        waking.reload()
        afterPrayer.reload()
        tasbih.reload()
        prayer.reload()
        calendar.reload()
        ramadan.reload()
        reminders.reload()
        reminders.replan()
    }

    // MARK: Backup and «حذف كل البيانات»

    /// «تصدير نسخة احتياطية» (spec/backup/envelope-v2.md).
    func makeBackupExport() -> BackupExportModel {
        BackupExportModel(exporter: BackupExporter(database: database), now: { Self.now() })
    }

    /// «حذف كل البيانات» (spec/schema.md "Delete all data"): every user table is emptied in one transaction, then
    /// every model reads the empty tables, the reminders are replanned (nothing is planned) and every pending and
    /// delivered notification, the diagnostics times, the import offer's flag, the أخرى layout and the time-left style
    /// are cleared.
    /// Returns whether the data was deleted; a failure is reported and changes nothing.
    @discardableResult
    func deleteAllData() async -> Bool {
        do {
            try database.deleteAllUserData()
        } catch {
            failure = "تعذّر حذف البيانات من هذا الجهاز. (\(error.localizedDescription))"
            return false
        }
        flags.removeObject(forKey: Self.importOfferClosedKey)
        offersWebImport = true
        otherLayout = .list
        flags.removeObject(forKey: Self.otherLayoutKey)
        timeLeftStyle = .inline
        flags.removeObject(forKey: Self.timeLeftStyleKey)
        rootTab = .adhkar
        moreSection = nil
        flags.removeObject(forKey: Self.rootTabKey)
        settings.reload()
        applyAdvanceUnfinished()
        adhkar.reload(longAdhkarLast: settings.longOrder == .last)
        ruqyah.reload()
        suwar.reload()
        sleep.reload()
        salawat.reload()
        waking.reload()
        afterPrayer.reload()
        tasbih.reload()
        prayer.reload()
        calendar.reload()
        ramadan.reload()
        followPeriod(at: Self.now())
        otherSection = nil
        await reminders.eraseAll()
        return true
    }

    /// A file opened in the app (Files, the share sheet, AirDrop), read while its security scope is open.
    func openTransferFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        pendingTransferFile = PendingTransferFile(data: TransferImportModel.read(url))
        // The import sheet is HomeView's; it shows in the الأذكار tab.
        rootTab = .adhkar
    }

    private static func today(now: Date = Date()) -> String {
        SessionCalendar.localDate(of: Self.now(now), in: .current)
    }

    /// Now, moved by ``TestHooks/dayOffset`` in Debug builds.
    static func now(_ now: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .day, value: TestHooks.dayOffset, to: now) ?? now
    }
}

/// A file waiting to be imported; each opening is shown, even of the same file again.
struct PendingTransferFile: Identifiable {
    let id = UUID()
    let data: Data?
}
