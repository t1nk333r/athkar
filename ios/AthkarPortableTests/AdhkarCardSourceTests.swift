import AthkarCore
import Foundation
import XCTest
@testable import AthkarModels

/// The card's source chip and well over the shipped adhkar, and the rule's edges on synthetic items. The PWA's
/// `cardSource` applies the same rule, and spec/sessions/fixtures/card-source.json records its results.
final class AdhkarCardSourceTests: XCTestCase {
    /// The repository: this file is in `ios/AthkarPortableTests`.
    private static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    /// The PWA's `cardDetails` for every shipped item and for synthetic items on the rule's edges, written by
    /// tools/fixtures-generate.mjs from index.html.
    func testMatchesThePWAsCardSourceFixture() throws {
        let data = try Data(contentsOf: Self.repo.appendingPathComponent("spec/sessions/fixtures/card-source.json"))
        let fixture = try JSONDecoder().decode(CardSourceFixture.self, from: data)
        let adhkar = try PortableTestSupport().content.adhkar
        let shipped = Dictionary((adhkar.morning + adhkar.evening).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        XCTAssertGreaterThan(fixture.cases.count, 50)
        for entry in fixture.cases {
            let input = entry.input
            let item: AdhkarItemContent
            if let text = input.text {
                item = AdhkarItemContent(id: input.id, kind: "dhikr", text: text, details: input.details ?? [],
                                         noteIndex: input.noteIndex)
            } else {
                item = try XCTUnwrap(shipped[input.id], "\(entry.name) is not in the pack")
            }
            let source = item.cardSource.map { CardSourceFixture.Source(index: $0.index, text: $0.text,
                                                                        label: $0.accessibilityLabel) }
            XCTAssertEqual(source, entry.expected.source, entry.name)
            XCTAssertEqual(item.wellDetails, entry.expected.wellDetails, entry.name)
            XCTAssertEqual(item.hasExtendedDetails, entry.expected.hasExtendedDetails, entry.name)
        }
    }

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
    init(id: String, kind: String, text: String, details: [String], noteIndex: Int? = nil) {
        self.init(id: id, kind: kind, edition: nil, text: text, prefix: nil, details: details, count: nil,
                  countLabel: nil, targetOptions: nil, noteIndex: noteIndex, reviewTitle: nil, reviewCopy: nil)
    }
}

/// spec/sessions/fixtures/card-source.json.
private struct CardSourceFixture: Decodable {
    struct Source: Decodable, Equatable {
        var index: Int
        var text: String
        var label: String
    }

    struct Case: Decodable {
        struct Input: Decodable {
            var id: String
            var text: String?
            var details: [String]?
            var noteIndex: Int?
        }

        struct Expected: Decodable {
            var source: Source?
            var wellDetails: [String]
            var hasExtendedDetails: Bool
        }

        var name: String
        var input: Input
        var expected: Expected
    }

    var cases: [Case]
}
