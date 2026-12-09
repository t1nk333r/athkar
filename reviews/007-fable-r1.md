# Review: Athkar follow-up 007 (quick card index), round 1

- Reviewer: Claude Fable 5.1 (independent, opposite family to the Opus 5.5 author). Read-only; no Swift run.
- Worktree: `/home/t1nk33r/Projects/athkar-followups/mars-007-card-index`, branch `task/athkar-007-card-index`.
- Head reviewed: **f8d76fcc3bc174114a2c68816496a413762b396a** (one commit, "Deck: open a quick card index from
  the position", signed off) over base 719becf. `git diff --check` is clean; the diff touches only the eight
  listed files; nothing in `content/`, `spec/` fixtures, `index.html`, `sw.js` or `tools/` changed.
- Policy read: `/home/t1nk33r/.agents/AGENTS.md` (sha256 55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507)
  and the worktree's `AGENTS.md`.
- Date: 2026-10-17.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head f8d76fc, conditional on the coordinator's Linux SDK
compilation and portable XCTest run of this head passing (nothing has been compiled yet; I did not run Swift).
The spec §4 contract and the plan's design contract are implemented in full as far as reading can establish.
Every iOS-runtime acceptance item stays open until a device run; the required unrun cases are listed under
Completeness. No finding below needs a code change before integration.

## Findings

### 1. Non-blocking, inherited from 003-F3. The index refuses every choice while any deck's roll is failing

- `ios/Athkar/Deck/DeckView.swift:252` (`guard !ensureCurrentDay(), let target = model.destination(of: choice)`),
  with `ios/Athkar/App/AppModel.swift:165-171` (stack head 1690ced `:119-125`, unchanged).
- `ensureCurrentDay()` returns true whenever either deck's date differs from today. With 002's `pendingDay`
  and 003's read-before-publish, a failing load keeps that date stale, so the guard returns true on every call.
- Scenario: midnight passes, the adhkar load fails once and keeps failing. The reader is on the ruqyah deck,
  whose roll succeeded. «السابق»/«التالي» still move (they never consult the day), but every index choice is
  dropped with the position announced, on all three decks, until the adhkar load succeeds. Nothing is written,
  nothing navigates onto a wrong deck; the index is merely browse-only during the fault.
- Fix: the F3 per-deck gate removes this by construction. If 007 wants to be independent of it, keep the
  `ensureCurrentDay()` call for its rollover side effect and decide by `model.destination(of:)` alone: it already
  returns nil when the deck changed (rollover, reset, reorder) or the row is no longer reachable, which is the
  spec's literal condition. The rollover UI test (`DeckIndexUITests.swift:147-162`) still passes under that
  variant because the rolled deck differs in counts and position. I would leave 007 as is and fold it into F3.

### 2. Non-blocking. The plan's Reduce Motion UI case has no test

- `ios/AthkarUITests/DeckIndexUITests.swift` (whole file); plan `plans/007-card-index.md` Verification lists
  "reduced motion" among the cases `DeckIndexUITests` must cover. No method sets it, and the repository has no
  launch hook for it (`grep -ri reducemotion ios/AthkarUITests ios/Athkar/App/TestHooks.swift` is empty).
- Behaviour is correct by construction: the index adds no animation of its own, `DeckIndexView.swift:40-42`
  scrolls to the current row without animation, and selection goes through the existing `show()` branch at
  `DeckView.swift:232-236`. A hook would touch `TestHooks.swift`, which is outside 007's owned paths.
- Fix: coordinator records "Reduce Motion while selecting from the index" as a required unrun device case, or
  authorises a one-line `TestHooks` override in a later delta.

### 3. Non-blocking, coordinator. New copy string has no key in spec §11

- `ios/Athkar/Deck/DeckIndexView.swift:69`: «يُتاح بعد إكمال {noun} {n}» (lock note and disabled-row hint), also
  hard-coded in `DeckIndexUITests.swift:25,171`.
- Spec §11 says its table seeds `content/ui-copy.json`; it has `deck.index.adhkar.title/.hint`,
  `deck.index.ruqyah.title/.hint` and `deck.index.row.hint` (all matched exactly by the code) but no key for the
  lock note. The spec is outside 007's scope.
- Fix: add `deck.index.lock` | يُتاح بعد إكمال {noun} {n} to spec §11 in the coordinator's plans commit.

### 4. Non-blocking. Visibility seam is wider than "narrow"

- `ios/Athkar/Deck/DeckCardView.swift:360` drops `private` from the whole `DhikrCardBody` view to reach the
  static `quranText(_:size:)` at `:345`; only that function is used (`DeckIndexView.swift:157`). `CardNumber` at
  `:491` is reused as a view, so its change is the intended one.
- Scenario: none at runtime; it only makes a card-internal view constructible from elsewhere.
- Fix (optional, later delta): move `quranText` into an internal `enum QuranRendering` and restore `private` on
  `DhikrCardBody`.

### 5. Non-blocking. Row text follows Dynamic Type and line spacing but not the text-size setting

- `ios/Athkar/Deck/DeckIndexView.swift:147`: `let size = 17 * metrics.typeScale`. The card uses
  `metrics.dhikrText`/`quranText` (`ReadingMetrics.swift:45-47`), which also apply the small/medium/large
  `textSize` setting. Line spacing (`dhikrLineHeight`/`quranLineHeight`) and palette are honoured; the fonts
  and the Mushaf encoding are the card's.
- Spec §4 requires palette and reading fonts, not the text-size step, and `ReviewCardBody` sizes its copy the
  same way (`DeckCardView.swift:454`), so this is consistent, not wrong.
- Fix (optional): derive the row size from `metrics.dhikrText` scaled down, if the design reviewer wants the
  three text-size steps visible in the index.

### 6. Non-blocking, device run. The lock-note query depends on the combined element's type

- `ios/AthkarUITests/DeckIndexUITests.swift:25,71,97,171` use `app.staticTexts["deck.index.lock"]`; the view is an
  `HStack` with `.accessibilityElement(children: .combine)` (`DeckIndexView.swift:82-83`). Combining a hidden
  image and a `Text` should keep the static-text trait, but if the element surfaces as `.other`, lines 71 and 97
  pass vacuously and 25/171 report `<missing>`.
- Fix: query with `app.descendants(matching: .any).matching(identifier: "deck.index.lock").firstMatch`, as
  `UITestSupport.swift:43` already does for the counter.

## Completeness against spec §4 and plan 007

Spec §4 "Native quick index", item by item:

- Position is a button at least 44 pt: `DeckView.swift:178-202` (`minHeight: 44`, capsule content shape,
  `deck.position` identifier and spoken label kept, hint strings exactly as §11). Met.
- RTL sheet titled «فهرس الورد»/«فهرس الرقية» with «إغلاق»: `DeckIndexView.swift:45-52`; RTL and colour scheme
  come from the root (`AthkarApp.swift:24,40`). Met.
- Every card in current deck order with original number, opening text or surah/range, counter status, current
  marker; review rows show the warning and no counter; Quran text through the card's rendering:
  `DeckIndexView.swift:17,110,113,146-176,179-206`, `card.number` is content order. Met.
- Earlier and current rows open; a later row only when every intervening step satisfies the lock; locked rows
  visible and disabled; manual completion unlocks adhkar; ruqyah free: `DeckModel.swift:220-223` over
  `canMoveForward` (`AdhkarDeckModel.swift:120-124`, `RuqyahDeckModel.swift:67`); rows split at the first
  unreachable index, which is provably the first card whose own step fails, so the note names the right card
  (`DeckIndexView.swift:20,28-33`). Met.
- Opening cancels pending advance, closing does not reschedule: `DeckView.swift:241-245`; nothing on the dismiss
  path schedules. Met.
- Selection never changes counts, targets or completion: only `show()` is called. Met.
- Dismiss first, resolve by card ID against the current deck, recheck rollover and reachability, navigate and
  announce; on a changed deck or unreachable row keep the current card and announce: `onDismiss` at
  `DeckView.swift:106`, `showChosenCard` `:249-257`, `destination(of:)` `DeckModel.swift:231-236` (snapshot
  equality plus `canReach`). The snapshot test is stricter than "rollover changed the deck" (any count, order
  or position change also cancels), which is safe because nothing but a rollover can change the deck under a
  modal sheet. Met.
- Selecting the current row only dismisses: `DeckIndexView.swift:59-64`. Met.
- Row labels use `card.progressLabel`, never encoded Quran text; value is the deck position:
  `DeckIndexView.swift:137-141`. Met.
- Wrap rows at large sizes, Reduce Motion, RTL, palette, reading fonts: two-line opening, unanimated scroll,
  leading-aligned marker, palette and `ReadingFont` throughout. Met by reading; device confirmation open.

Plan 007 beyond the spec:

- "Ask task 005 for read-only design conformance review before implementation": no evidence in the worktree
  or commit. The author left no structured result, bundle or check log; treat the author's verification as
  not performed. The coordinator's current Linux run supplies the SDK compile and portable results.
- "Update deck.position tests to find the new button": `UITestSupport.swift:44`, the only consumer. Met.
- "Narrow visibility seam": see finding 4.
- Verification cases for `DeckIndexUITests`: morning/evening/ruqyah, changed long-order, manual completion,
  selecting during pending advance, RTL accessibility (labels, values, traits), disabled locked rows, rollover
  while open, largest text sizes, dark mode: present. Reduced motion: absent (finding 2). Long titles: only
  through the screenshots.

Required unrun iOS runtime cases (name each in the PR body; they keep the runtime criteria open):

- `DeckIndexUITests.testPositionOpensTheMorningIndexWithLaterRowsLocked`
- `DeckIndexUITests.testChoosingARowNavigatesWithoutCounting`
- `DeckIndexUITests.testManualCompletionOpensEveryRowWithoutCompletingThem`
- `DeckIndexUITests.testEveningAndRuqyahIndexes`
- `DeckIndexUITests.testLongOrderRowsFollowTheDeckAndKeepTheirNumbers`
- `DeckIndexUITests.testOpeningTheIndexCancelsThePendingAdvance`
- `DeckIndexUITests.testRolloverWhileTheIndexIsOpenKeepsTheNewDaysCard`
- `DeckIndexUITests.testReviewRowNeverLocksTheIndex`
- `DeckIndexUITests.testDarkIndexScreenshot` (attachments `deck-position-dark`, `deck-index-dark`)
- `DeckIndexUITests.testLargestTextSizesKeepThePositionAndRowsUsable` (attachments `deck-position-xxxl`,
  `deck-index-ax-xxxl`)
- Reduce Motion while selecting from the index (no test exists)
- The existing deck UI suites that read `deck.position`, now a button (`UITestSupport.expectPosition`)
- VoiceOver on device: position button label and hint, row label/value/selected trait, disabled-row hint

## Swift 6 compile reading (SDK iOS 27, deployment iOS 17, `SWIFT_VERSION` 6.0)

I found no construct I expect to fail. The ones worth naming:

- `DeckView.swift:106` `.sheet(item:onDismiss:content:)` with a `@MainActor` method reference as `onDismiss`:
  same pattern as `HomeView.swift:77` (`onDismiss: confirmChosenScope`), which the base already compiles.
- `DeckView.swift:52-62` nested `DeckSheet` with `switch` expressions in `id`: Swift 5.9+, fine at 6.x.
- `DeckIndexView.swift:25,31` `ForEach` over an `ArraySlice` of `enumerated()` tuples with a two-parameter
  closure and `id: \.element.id`: tuple destructuring of a single tuple parameter and tuple key paths are
  both supported.
- `DeckIndexView.swift:17-20` `let` declarations before `NavigationStack` in `body`: result-builder local
  declarations, already used at `DeckView.swift:65-66`.
- `DeckIndexView.swift:41` `rows[safe: current]`: the `Array` extension at `AdhkarDeckModel.swift:318`.
- No `onChange` is used; `presentationDetents` (iOS 16), `AccessibilityNotification` (iOS 17) and the `@Entry`
  environment key are within the deployment target and the existing SDK.
- Portable Linux target: `Package.swift:29` excludes `Deck/DeckIndexView.swift` from `AthkarModels`; `sources`
  is explicit anyway, so SwiftUI never enters that target. `DeckModel.swift:201-236` uses only `cards`,
  `currentIndex`, `canMoveForward` and `Equatable` on `DeckCard`: platform-free. The test file imports
  `AthkarCore`, `Foundation`, `XCTest` and `@testable AthkarModels` only, and uses `@MainActor` test methods
  exactly as `PortableModelTests.swift` does.
- `AthkarUITests` is not compiled on Linux at all; I read it line by line against `UITestSupport.swift` and
  found no missing helper or signature mismatch.

## Tests

- Portable `DeckIndexReachabilityTests` run the production `AdhkarSessionModel`/`AdhkarDeckModel` and
  `RuqyahDeckModel` over `AppDatabase.inMemory()` with the repository's real packs (`PortableTestSupport`),
  and cover: locked later rows, a read card behind an unread one staying closed (catches single-step or
  `isComplete`-only shortcuts), an equivalence property against stepping `canMoveForward` from every start
  after long-order, manual completion including a reload from the database and the other period's lock,
  review items, ruqyah freedom, long-order numbering, and `destination` across rollover (real `roll(to:)`),
  reset, reorder and re-lock. They are meaningful regressions for `canReach` and `destination`, not smoke.
- Portable gap, minor: no case where only `currentIndex` moved between choice and resolution.
- UI test identifiers match the views: `deck.position`, `deck.index.list`, `deck.index.row.<id>`,
  `deck.index.close`, `deck.index.lock`, navigation-bar titles, `settings.theme`/«داكن» (same on the stack).
  Expected labels, positions and summaries check out against the content: `morning-25` is item 26 and
  `morning-26` item 25; with long order row 22 is `morning-26` (٢٥) and row 23 `morning-20` (٢٠, default
  target 100); `morning-05` is single-count; the review pack item has no count; ruqyah has 15 segments and 33
  repeats; `qaf-1-8` label format matches `RuqyahDeckModel.swift:163-165`.

## Integration with the open stack and task 002

- Onto `integrate-008-pub` at 1690ced: a plain `git apply --check` of the diff fails only at
  `ios/Package.swift:26` (008 reshaped the exclude list: `Qibla` split into two entries, three sources added);
  `--3way` applies all eight files cleanly, so `git cherry-pick f8d76fc` will succeed. The merged exclude list
  adds `Deck/DeckIndexView.swift` next to the other SwiftUI files; with explicit `sources` the compiled set is
  unchanged either way. No other file overlaps the stack.
- Onto task 002 at 97f8c18: applies cleanly; 002 touches only `AdhkarDeckModel.swift` and
  `AdhkarPersistenceTests.swift`. `AdhkarDeckModel(period:session:)`, `roll(to:)`, `setManualCompletion`,
  `applyLongOrder`, `tap`, `show` and `resetCard` keep the signatures the portable tests call.
- 002 `pendingDay`: `tap`, `setTarget`, `resetCard`, `setManualCompletion` and `reset` are gated by
  `dayIsCurrent()`; `show` and `applyLongOrder` are not, so index navigation on the shown deck still works.
  `canReach` reads only published `cards`/`indices`, so it offers exactly what the deck shows. While a load
  keeps failing the deck (and therefore the index) shows the earlier day's rows; every selection is dropped by
  `ensureCurrentDay()` returning true (finding 1), and once the load succeeds `destination` returns nil
  because the snapshot differs. The index can never navigate on a stale day after a successful roll.
- 003 candidate model: `RuqyahDeckModel` publishes `cards`/`currentIndex` only after a successful read or write;
  `show` writes nothing; `canReach` is always true for ruqyah. No interaction.
- 003-F3: matters only as finding 1 (browse-only index during a failing roll, across decks). Not a 007 defect.

## Verified as correct

- Haptic guard `card.target > 1` intact at `DeckView.swift:263`; tap, target, reset and advance paths untouched.
- `DeckCardView.swift` changes are two `private` removals and nothing else.
- Spoken position, hints, titles, Close and row hint match spec §11 character for character.
- `firstLocked` split is sound: reachability is monotone past the current index, and the card named in the
  note is the one whose step fails.
- Current-row marker is on the leading (right, RTL) edge with the selected trait; numeric status is forced
  left-to-right as on the card (`DeckCardView.swift:145`).
- Index sheet gets palette and reading metrics explicitly; `typeScale` is computed above the home view's
  `...xxxLarge` cap, so row text keeps growing at accessibility sizes as the card text does.
- `onDismiss` is shared with the source sheet; `indexChoice` is nil there and on swipe-dismiss, so no stray
  navigation or announcement.
- Commit is signed off; no plan files, `PROJECT_MAP.md` or other tasks' files were edited.
