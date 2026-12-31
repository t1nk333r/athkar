import AthkarCore
import Foundation
import XCTest
@testable import AthkarModels

/// «التنقل دون إكمال العدد» (``DeckModel/advancesUnfinished``) on the production deck models and database: off, a card
/// whose count is not finished keeps «التالي» and the forward swipe waiting; on, every deck may leave it for the next
/// card, never past the last, and leaving it counts nothing.
final class AdvanceUnfinishedTests: XCTestCase {
    @MainActor
    func testAdhkarDecksMoveOnWithoutCounting() throws {
        let support = try PortableTestSupport()
        let session = try support.makeAdhkar()
        let morning = AdhkarDeckModel(period: .morning, session: session)
        let evening = AdhkarDeckModel(period: .evening, session: session)
        try assertLockLifts(morning)
        XCTAssertFalse(session.isComplete(.morning))
        morning.advancesUnfinished = true
        XCTAssertTrue(evening.advancesUnfinished, "both periods share the session's choice")
        XCTAssertTrue(evening.canMoveForward(from: 0))
    }

    @MainActor
    func testRuqyahMovesOnWithoutCounting() throws {
        let support = try PortableTestSupport()
        try assertLockLifts(try support.makeRuqyah())
    }

    @MainActor
    func testSuwarMovesOnWithoutCounting() throws {
        let support = try PortableTestSupport()
        try assertLockLifts(try support.makeSuwar())
    }

    @MainActor
    func testReadingDecksMoveOnWithoutCounting() throws {
        let support = try PortableTestSupport()
        try assertLockLifts(try support.makeReading(.sleep))
        try assertLockLifts(try support.makeReading(.salawat))
        try assertLockLifts(try support.makeReading(.waking))
        try assertLockLifts(try support.makeAfterPrayer())
    }

    /// From the deck's first unfinished card: locked while off; on, the next card opens, the quick index reaches every
    /// card, the left card stays unfinished and the summary does not move; the last card has no next. Off again, the
    /// lock is back.
    @MainActor
    private func assertLockLifts(_ deck: some DeckModel, file: StaticString = #filePath, line: UInt = #line) throws {
        let start = try XCTUnwrap(deck.cards.indices.first { !deck.cards[$0].isComplete && $0 < deck.cards.count - 1 },
                                  "\(deck.definition.title) has an unfinished card", file: file, line: line)
        deck.show(start)
        XCTAssertFalse(deck.advancesUnfinished, file: file, line: line)
        XCTAssertFalse(deck.canMoveForward(from: start), "\(deck.definition.title): locked by default",
                       file: file, line: line)
        XCTAssertFalse(deck.canReach(deck.cards.count - 1), file: file, line: line)
        let summary = deck.summary

        deck.advancesUnfinished = true
        XCTAssertTrue(deck.canMoveForward(from: start), "\(deck.definition.title): unlocked", file: file, line: line)
        XCTAssertTrue(deck.cards.indices.allSatisfy { deck.canReach($0) }, file: file, line: line)
        XCTAssertFalse(deck.canMoveForward(from: deck.cards.count - 1), "the last card has no next",
                       file: file, line: line)
        deck.show(start + 1)
        XCTAssertEqual(deck.currentIndex, start + 1, file: file, line: line)
        XCTAssertFalse(deck.cards[start].isComplete, "leaving a card does not count it", file: file, line: line)
        XCTAssertEqual(deck.summary, summary, file: file, line: line)

        deck.advancesUnfinished = false
        XCTAssertFalse(deck.canMoveForward(from: start), file: file, line: line)
    }
}
