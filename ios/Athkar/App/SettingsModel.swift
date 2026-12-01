import AthkarCore
import Foundation
import Observation

/// Reading and appearance settings (`settings` table). Each change is written at once; SQLite is the only store.
/// A change the database refuses is put back and reported once, so the settings always show what is saved.
@MainActor
@Observable
final class SettingsModel {
    var theme: Theme { didSet { write(theme, .theme) { self.theme = oldValue } } }
    var colourTheme: ColourTheme { didSet { write(colourTheme, .colourTheme) { self.colourTheme = oldValue } } }
    var textSize: TextSize { didSet { write(textSize, .textSize) { self.textSize = oldValue } } }
    var lineSpacing: LineSpacing { didSet { write(lineSpacing, .lineSpacing) { self.lineSpacing = oldValue } } }
    var haptics: Bool { didSet { write(haptics, .haptics) { self.haptics = oldValue } } }
    var homePrayerRow: Bool { didSet { write(homePrayerRow, .homePrayerRow) { self.homePrayerRow = oldValue } } }
    private(set) var longOrder: LongOrder
    private(set) var longOrderPromptAnswered: Bool
    /// «التنقل دون إكمال العدد»: the decks' forward lock lifted. Set through ``AppModel/setAdvanceUnfinished(_:)``,
    /// which hands it to the decks.
    private(set) var advanceUnfinished: Bool

    @ObservationIgnored private let repository: SettingsRepository
    @ObservationIgnored private let report: (any Error) -> Void
    /// Set while a refused value is put back, which the observers must not write again.
    @ObservationIgnored private var isRestoringValue = false

    init(repository: SettingsRepository, report: @escaping (any Error) -> Void) throws {
        self.repository = repository
        self.report = report
        theme = try repository.value(for: .theme)
        colourTheme = try repository.value(for: .colourTheme)
        textSize = try repository.value(for: .textSize)
        lineSpacing = try repository.value(for: .lineSpacing)
        haptics = try repository.value(for: .haptics)
        homePrayerRow = try repository.value(for: .homePrayerRow)
        longOrder = try repository.value(for: .longOrder)
        longOrderPromptAnswered = try repository.value(for: .longOrderPromptAnswered)
        advanceUnfinished = try repository.value(for: .advanceUnfinished)
    }

    /// After a transfer import (``TransferImportModel``): the stored values are read again and shown, without writing
    /// them back. A value that cannot be read keeps what is shown.
    func reload() {
        do {
            let theme: Theme = try repository.value(for: .theme)
            let colourTheme: ColourTheme = try repository.value(for: .colourTheme)
            let textSize: TextSize = try repository.value(for: .textSize)
            let lineSpacing: LineSpacing = try repository.value(for: .lineSpacing)
            let haptics: Bool = try repository.value(for: .haptics)
            let homePrayerRow: Bool = try repository.value(for: .homePrayerRow)
            let longOrder: LongOrder = try repository.value(for: .longOrder)
            let answered: Bool = try repository.value(for: .longOrderPromptAnswered)
            let advanceUnfinished: Bool = try repository.value(for: .advanceUnfinished)
            restoreWithoutWriting {
                self.theme = theme
                self.colourTheme = colourTheme
                self.textSize = textSize
                self.lineSpacing = lineSpacing
                self.haptics = haptics
                self.homePrayerRow = homePrayerRow
            }
            self.longOrder = longOrder
            longOrderPromptAnswered = answered
            self.advanceUnfinished = advanceUnfinished
        } catch {
            report(error)
        }
    }

    /// Saves the long-order choice, then shows it. `false` when the save failed: the error is reported and nothing
    /// changes.
    @discardableResult
    func setLongOrder(_ value: LongOrder) -> Bool {
        do {
            try repository.set(value, for: .longOrder)
        } catch {
            report(error)
            return false
        }
        longOrder = value
        return true
    }

    /// Saves «التنقل دون إكمال العدد», then shows it. `false` when the save failed: the error is reported and nothing
    /// changes.
    @discardableResult
    func setAdvanceUnfinished(_ enabled: Bool) -> Bool {
        do {
            try repository.set(enabled, for: .advanceUnfinished)
        } catch {
            report(error)
            return false
        }
        advanceUnfinished = enabled
        return true
    }

    /// Saves the answer to the one-time long-order question, the order and the answered flag together, then shows
    /// it. `false` when the save failed: the error is reported, nothing changes and the question stays unanswered.
    func answerLongOrderPrompt(_ value: LongOrder) -> Bool {
        do {
            try repository.setLongOrderDecision(value)
        } catch {
            report(error)
            return false
        }
        longOrder = value
        longOrderPromptAnswered = true
        return true
    }

    /// The observers' save. A refused value is put back by `restore`, without writing it again, before the error is
    /// reported.
    private func write<Value>(_ value: Value, _ key: SettingKey<Value>, restore: () -> Void) {
        guard !isRestoringValue else { return }
        do {
            try repository.set(value, for: key)
        } catch {
            restoreWithoutWriting(restore)
            report(error)
        }
    }

    private func restoreWithoutWriting(_ restore: () -> Void) {
        isRestoringValue = true
        defer { isRestoringValue = false }
        restore()
    }
}
