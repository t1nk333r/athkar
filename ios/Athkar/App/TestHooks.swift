import AthkarCore
import Foundation

/// Controls for the UI tests, honoured in Debug builds only; Release builds use the real clock and the PWA timings.
enum TestHooks {
    /// Whole days added to today's date, read on every call from the file named by `ATHKAR_UITEST_DAY_OFFSET_FILE`,
    /// so a test can move the running app to the next day without touching the simulator's clock.
    static var dayOffset: Int {
        #if DEBUG
        guard let path = ProcessInfo.processInfo.environment["ATHKAR_UITEST_DAY_OFFSET_FILE"],
              let text = try? String(contentsOfFile: path, encoding: .utf8)
        else { return 0 }
        return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        #else
        return 0
        #endif
    }

    /// The adhkar period the app opens on (`ATHKAR_UITEST_PERIOD`, `morning` or `evening`) instead of the clock's, so a
    /// test finds the same deck at any time of day.
    static var period: Period? {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATHKAR_UITEST_PERIOD"].flatMap(Period.init(rawValue:))
        #else
        nil
        #endif
    }

    /// Replaces the auto-advance delay (`ATHKAR_UITEST_ADVANCE_DELAY_MS`), so a test can act while an advance is
    /// pending.
    static var advanceDelayMs: Int? {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATHKAR_UITEST_ADVANCE_DELAY_MS"].flatMap { Int($0) }
        #else
        nil
        #endif
    }

    /// Replaces how long taps are ignored after a horizontal swipe (`ATHKAR_UITEST_TAP_SUPPRESSION_MS`), so a test's
    /// tap lands inside the window however slowly the runner delivers it.
    static var tapSuppressionMs: Int? {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATHKAR_UITEST_TAP_SUPPRESSION_MS"].flatMap { Int($0) }
        #else
        nil
        #endif
    }

    /// Reads the manifest and packs from this directory instead of the app bundle
    /// (`ATHKAR_UITEST_CONTENT_DIR`), so a test can run on a small pack of its own.
    static var contentDirectory: URL? {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATHKAR_UITEST_CONTENT_DIR"].map { URL(fileURLWithPath: $0) }
        #else
        nil
        #endif
    }

    /// A fixed compass heading in degrees (`ATHKAR_UITEST_HEADING`), so the القبلة screen has a heading on a simulator,
    /// which has no compass.
    static var heading: Double? {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATHKAR_UITEST_HEADING"].flatMap { Double($0) }
        #else
        nil
        #endif
    }

    /// A UI test sees «ما الجديد» with `ATHKAR_UITEST_WHATS_NEW=1`, as after an update; otherwise a test starting from
    /// an empty database is a fresh install, which never shows it.
    static var showsWhatsNew: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATHKAR_UITEST_WHATS_NEW"] == "1"
        #else
        false
        #endif
    }

    /// A UI test that starts from an empty database (`--reset-data`) is offered the first-launch import only with
    /// `ATHKAR_UITEST_IMPORT_OFFER=1`; otherwise the offer is closed for good, so the أخرى list keeps its layout in
    /// every other test and its relaunches.
    static func hidesImportOffer(arguments: [String]) -> Bool {
        #if DEBUG
        arguments.contains("--reset-data") && ProcessInfo.processInfo.environment["ATHKAR_UITEST_IMPORT_OFFER"] != "1"
        #else
        false
        #endif
    }
}
