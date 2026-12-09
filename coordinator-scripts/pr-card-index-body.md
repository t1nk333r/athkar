The deck position «N من M» is now a 44-point button. It opens a quick index of the deck: «فهرس الورد» for adhkar and «فهرس الرقية» for ruqyah. This implements the native quick index in spec §4. It is follow-up task 007 from `plans/`.

It is stacked on #22, which sits on #21, #20, #19 and #18. Merge them in order.

## Behaviour

- **Rows**: every card appears in the current deck order. Each row shows:
  - the card's original number;
  - its opening text, drawn through the card's own Quran rendering, or its surah and range;
  - its counter status;
  - a marker on the current row.

  Review items show their warning and no counter. Row labels use the card's spoken progress label and never the encoded Quran text.
- **Reachability** (`DeckModel.canReach`): earlier rows and the current row always open. A later row opens only when every step between satisfies the deck's existing `canMoveForward`, so manual completion unlocks adhkar and native ruqyah stays free. Locked rows stay visible but disabled, under a note that names the card to read first.
- **Navigation**:
  - Opening the index cancels a pending auto-advance, and closing it doesn't reschedule it.
  - Choosing a row dismisses the index first. The choice is then resolved by card ID against the current deck. A day rollover, a changed deck or a row that's no longer reachable keeps the current card and announces its position.
  - Selecting a row never counts, retargets or completes anything. Selecting the current row only dismisses.
- **Structure**:
  - One enum-driven sheet now serves both sources and the index.
  - Palette and reading metrics are passed in explicitly.
  - `DeckCardView` only loses two `private` modifiers, so the index can reuse `CardNumber` and the Quran text rendering.
  - The portable target excludes the SwiftUI `DeckIndexView.swift`. `canReach` and `destination(of:)` are platform-free.
- The `card.target > 1` haptic guard and the tap, target, reset and advance paths are unchanged. Content, fixtures and the PWA are unchanged.

## Provenance and review

This is the reviewed author commit, replayed onto #22's head `41890dd`. The cherry-pick was clean. In `ios/Package.swift` it only adds the `Deck/DeckIndexView.swift` exclude. The other seven files are byte-identical to the reviewed head `f8d76fc`.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| c7f9fef | f8d76fc | Claude Opus 5.5 | Claude Fable 5.1, head f8d76fc approved 2026-10-17 |

The source was written on a host without Swift. The checks below are its first compilation.

## Linux evidence

Run on Luna with Swift 6.4 and `--jobs 2`, with the runners holding the shared and project lane locks.

At the reviewed author head `f8d76fc`, 10 `DeckIndexReachabilityTests` and 6 `PortableModelTests` passed in both Debug and Release.

At this PR's head `c7f9fef`:
- Portable XCTest Debug: 87 tests passed, 0 failures. That's 10 `DeckIndexReachabilityTests` plus the 77 from #22.
- Portable XCTest Release: the same 87 passed, 0 failures.
- AthkarCore Swift Testing: 120 tests in 25 suites passed.
- iOS SDK app compilation passed, including `DeckIndexView.swift` and the changed `DeckView.swift`.
- iOS SDK test build: `CopySwiftLibs` failed with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18, and zero iOS tests ran. `AthkarUITests` isn't compiled by any Linux route.
- `git diff --check` and both content checks passed.

The portable tests run the production adhkar and ruqyah models against the real packs and database. They cover:
- locked later rows, including a read card behind an unread one;
- equivalence with stepping `canMoveForward` after long order;
- manual completion, including after a reload;
- review items and ruqyah;
- long-order numbering;
- `destination(of:)` across rollover, reset, reorder and re-lock.

## Draft and BLOCKED

These required iOS runtime cases haven't run. Device access is tracked in #4.

- `DeckIndexUITests`:
  - `testPositionOpensTheMorningIndexWithLaterRowsLocked`
  - `testChoosingARowNavigatesWithoutCounting`
  - `testManualCompletionOpensEveryRowWithoutCompletingThem`
  - `testEveningAndRuqyahIndexes`
  - `testLongOrderRowsFollowTheDeckAndKeepTheirNumbers`
  - `testOpeningTheIndexCancelsThePendingAdvance`
  - `testRolloverWhileTheIndexIsOpenKeepsTheNewDaysCard`
  - `testReviewRowNeverLocksTheIndex`
  - `testDarkIndexScreenshot`, with attachments `deck-position-dark` and `deck-index-dark`
  - `testLargestTextSizesKeepThePositionAndRowsUsable`, with attachments `deck-position-xxxl` and `deck-index-ax-xxxl`
- The existing deck UI suites that read `deck.position`, which is now a button (`UITestSupport.expectPosition`).
- On a device:
  - Reduce Motion while selecting from the index. No test covers it, and there is no launch hook for it.
  - VoiceOver: the position button's label and hint, each row's label, value and selected trait, and the disabled-row hint.

The committed `ios/Athkar.xcodeproj` is stale and doesn't list `DeckIndexView.swift` or the new tests. Treat `ios/project.yml` as authoritative; an Xcode route must regenerate the project with XcodeGen, as #18 documents.

Plan 007 asked for a read-only design conformance review from task 005 before implementation. None was recorded.

**Follow-ups from review, not blocking:**

- While any deck's day load keeps failing, `ensureCurrentDay()` drops every index choice in all decks. The index is then browse-only. This comes from #19's shared day gate (003-F3) and is fixed by the per-deck gate in #25. #25 also takes the lock-note query and the spec §11 row below.
- The lock note «يُتاح بعد إكمال {noun} {n}» has no key in spec §11. Add `deck.index.lock`.
- The UI tests look the lock note up as a static text. If the combined element surfaces as another type, look it up with `descendants(matching: .any)`.
- `DhikrCardBody` lost `private` only so the index could reach its static `quranText`. That function could move into its own type.
- Row text follows Dynamic Type and line spacing but not the app's text-size step, the same as review cards.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
