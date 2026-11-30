import AthkarCore
import Foundation
import Testing

/// spec/search/search.md, with the cases in spec/search/fixtures/search.json.
struct ArabicSearchTests {
    private struct Fixture: Decodable {
        struct Normalize: Decodable {
            var input: String
            var superscriptAlef: String?
            var expected: String
        }

        struct Match: Decodable {
            var text: String
            var mushaf: Bool
            var query: String
            var matches: Bool
        }

        var normalize: [Normalize]
        var match: [Match]
    }

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: RepoFile.data("spec/search/fixtures/search.json"))
    }

    @Test func normalisesWhatAReaderDoesNotType() throws {
        for item in try fixture().normalize {
            let alef: ArabicSearch.SuperscriptAlef = item.superscriptAlef == "alef" ? .alef : .drop
            #expect(ArabicSearch.normalize(item.input, superscriptAlef: alef) == item.expected, "\(item.input)")
        }
    }

    @Test func matchesEveryWordInEitherReading() throws {
        for item in try fixture().match {
            let text = ArabicSearch.searchable(item.text, mushaf: item.mushaf)
            #expect(ArabicSearch.matches(ArabicSearch.words(item.query), in: text) == item.matches,
                    "\(item.query) in \(item.text)")
        }
    }

    @Test func aQueryOfMarksOrSingleLettersHasNoWords() {
        #expect(ArabicSearch.words("  ،؛ ًٌ  ").isEmpty)
        #expect(ArabicSearch.words("ق ك").isEmpty)
        #expect(ArabicSearch.words("ق الحي") == ["الحي"])
        #expect(!ArabicSearch.matches([], in: "الله"))
    }
}
