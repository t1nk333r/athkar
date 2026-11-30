import AthkarCore
import Testing

/// spec/search/search.md.
struct ArabicSearchTests {
    @Test(arguments: [
        ("أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ", "اعوذ بكلمات الله التامات"),
        ("ٱللَّهُ لَآ إِلَٰهَ إِلَّا هُوَ ٱلۡحَيُّ ٱلۡقَيُّومُۚ", "الله لا اله الا هو الحي القيوم"),
        ("ٱلرَّحۡمَٰنِ", "الرحمن"),
        ("سُبْحَانَ اللَّهِ وَبِحَمْدِهِ: مِائَةَ مَرَّةٍ.", "سبحان الله وبحمده مايه مره"),
        ("رَضِيتُ بِاللَّهِ رَبًّا", "رضيت بالله ربا"),
        ("عَلَىٰ", "علي"),
        ("مُؤْمِن وَسَائِل", "مومن وسايل"),
        ("ـــالله", "الله"),
        ("(سورة الأحزاب/٥٦)", "سوره الاحزاب 56"),
        ("  الصباح \n والمساء  ", "الصباح والمسا"),
        ("Ayat AL-Kursi", "ayat al kursi"),
    ])
    func normalisesWhatAReaderDoesNotType(_ input: String, _ expected: String) {
        #expect(ArabicSearch.normalize(input) == expected)
    }

    @Test func everyWordMustAppear() {
        let text = ArabicSearch.normalize("اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا")
        #expect(ArabicSearch.matches(ArabicSearch.words("بك اصبحنا"), in: text))
        #expect(ArabicSearch.matches(ArabicSearch.words("أَمسينا"), in: text))
        #expect(!ArabicSearch.matches(ArabicSearch.words("بك النشور"), in: text))
    }

    @Test func aQueryOfMarksMatchesNothing() {
        #expect(ArabicSearch.words("  ،؛ ًٌ  ").isEmpty)
        #expect(!ArabicSearch.matches([], in: "الله"))
    }
}
