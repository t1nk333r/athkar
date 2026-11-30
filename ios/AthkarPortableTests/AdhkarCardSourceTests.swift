import Foundation
import XCTest
@testable import AthkarModels

/// The card's source chip and «فضلها» well over the shipped adhkar, and the rule's edges on synthetic items. The PWA's
/// `cardSource` applies the same rule.
final class AdhkarCardSourceTests: XCTestCase {
    func testShippedItemsTakeTheirChipFromASuraNameOrANarration() throws {
        let morning = try PortableTestSupport().content.adhkar.morning
        func item(_ id: String) throws -> AdhkarItemContent { try XCTUnwrap(morning.first { $0.id == id }, id) }

        let kursi = try item("morning-01")
        XCTAssertEqual(kursi.cardSource?.text, "البقرة · ٢٥٥")
        XCTAssertEqual(kursi.cardSource?.accessibilityLabel, "سورة البقرة، الآية ٢٥٥")
        XCTAssertEqual(kursi.wellDetails.count, 1)
        XCTAssertTrue(try XCTUnwrap(kursi.wellDetails.first).hasPrefix("من قالها حين يصبح"))

        let ikhlas = try item("morning-02")
        XCTAssertEqual(ikhlas.cardSource?.text, "الإخلاص · ١ – ٤")
        XCTAssertEqual(ikhlas.cardSource?.accessibilityLabel, "سورة الإخلاص، الآيات من ١ إلى ٤")
        XCTAssertEqual(ikhlas.wellDetails, [])

        XCTAssertEqual(try item("morning-05").cardSource?.text, "رواه مسلم")
        XCTAssertEqual(try item("morning-05").wellDetails, [])
        // A trailing full stop, and the sheet's details after `noteIndex` stay out of both.
        XCTAssertEqual(try item("morning-13").cardSource?.text, "رواه أبوداود")
        XCTAssertEqual(try item("morning-13").wellDetails, [])

        // A virtue that ends with its narration keeps it there: no chip.
        XCTAssertNil(try item("morning-07").cardSource)
        XCTAssertEqual(try item("morning-07").wellDetails.count, 1)
        XCTAssertNil(try item("morning-22").cardSource, "«(يقولها ثلاث مرات إذا أصبح. رواه مسلم)» is not only a narration")
    }

    func testASuraWithoutAyahMarkersShowsOnlyItsName() {
        let item = AdhkarItemContent(id: "s-1", kind: "quran", text: "نص بلا أرقام", details: ["«البقرة»", "فضل"])
        XCTAssertEqual(item.cardSource, .init(index: 0, text: "البقرة", accessibilityLabel: "سورة البقرة"))
        XCTAssertEqual(item.wellDetails, ["فضل"])
    }

    func testOnlyTheFirstSourceBecomesTheChip() {
        let item = AdhkarItemContent(id: "s-2", kind: "dhikr", text: "ذكر", details: ["(رواه مسلم)", "(رواه أحمد)"])
        XCTAssertEqual(item.cardSource?.text, "رواه مسلم")
        XCTAssertEqual(item.wellDetails, ["(رواه أحمد)"])
    }
}

private extension AdhkarItemContent {
    init(id: String, kind: String, text: String, details: [String]) {
        self.init(id: id, kind: kind, edition: nil, text: text, prefix: nil, details: details, count: nil,
                  countLabel: nil, targetOptions: nil, noteIndex: nil, reviewTitle: nil, reviewCopy: nil)
    }
}
