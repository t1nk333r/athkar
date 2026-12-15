import SwiftUI

/// «ما الجديد»: shown once after the update that brought the widgets (``AppModel/showsWhatsNew``), never on a fresh
/// install. Each widget with an example, then how to add one. The examples are drawings in the app's colors, not
/// the widgets themselves, which only WidgetKit can show.
struct WhatsNewView: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                PageSection {
                    Text("أدوات جديدة تضعها على الشاشة الرئيسية أو شاشة القفل، فترى وقتك وأذكارك دون أن تفتح التطبيق.")
                        .font(.body)
                        .foregroundStyle(palette.textPrimary)
                        .accessibilityIdentifier("whatsNew.intro")
                }
                feature("الصلاة", id: "prayer",
                        text: "الصلاة القادمة والوقت الباقي على أذانها، ثم على إقامتها. بحجم صغير على الشاشة الرئيسية، وفي شاشة القفل كما كانت.") {
                    SmallPrayerExample()
                }
                feature("اليوم", id: "day",
                        text: "مواقيت يومك كلها والتاريخ الهجري، ومعها أذكار الصباح والمساء: اضغط على أيّ منهما لتفتحه.") {
                    DayExample()
                }
                feature("الأذكار", id: "adhkar",
                        text: "حلقة في شاشة القفل تمتلئ بما أتممته من أذكار الصباح حتى العصر، ثم من أذكار المساء.") {
                    AdhkarRingExample()
                }
                PageSection("طريقة الإضافة") {
                    step("الشاشة الرئيسية",
                         "اضغط مطوّلًا على مكان فارغ، ثم «تعديل» ← «إضافة أداة»، وابحث عن «بكرة وأصيلا».")
                    step("شاشة القفل",
                         "اضغط عليها مطوّلًا، ثم «تخصيص» ← «شاشة القفل»، واضغط على مكان الأدوات تحت الساعة.")
                }
            }
            .pageList()
            .navigationTitle("ما الجديد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .accessibilityIdentifier("whatsNew.done")
                }
            }
        }
    }

    private func feature<Example: View>(_ title: String, id: String, text: String,
                                        @ViewBuilder example: () -> Example) -> some View {
        PageSection(title) {
            VStack(spacing: 12) {
                example()
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("whatsNew.\(id)")
            }
            .padding(.vertical, 6)
        }
    }

    private func step(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A widget's rounded card, on the page's background so it stands out from the section's card.
private struct ExampleCard<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder let content: Content

    @Environment(\.palette) private var palette

    var body: some View {
        content
            .padding(14)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(palette.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(palette.border))
    }
}

/// The small prayer widget: Maghrib in an hour and a half.
private struct SmallPrayerExample: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ExampleCard(width: 158, height: 158) {
            VStack(alignment: .leading, spacing: 2) {
                Text("الصلاة القادمة").font(.caption).foregroundStyle(palette.textSecondary)
                Text("المغرب").font(.title.bold()).foregroundStyle(palette.textPrimary)
                Text("٥:٠٨ م · الإقامة ٥:١٨ م").font(.footnote).foregroundStyle(palette.textSecondary)
                Spacer(minLength: 0)
                Text("بعد ١:٢٨:١٤").font(.headline).foregroundStyle(palette.accentStrong)
                Capsule().fill(palette.accentSoft)
                    .frame(height: 5)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(palette.accent).frame(width: proxy.size.width * 0.65)
                        }
                    }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }
}

/// The day widget: the six times with Maghrib next, the morning adhkar done and 10 of the 24 evening ones.
private struct DayExample: View {
    @Environment(\.palette) private var palette

    private static let times: [(name: String, time: String, past: Bool)] = [
        ("الفجر", "٥:١٠", true), ("الشروق", "٦:٣٢", true), ("الظهر", "١١:٥٠", true),
        ("العصر", "٢:٥٢", true), ("المغرب", "٥:٠٨", false), ("العشاء", "٦:٣٨", false),
    ]

    var body: some View {
        ExampleCard(width: 330, height: 158) {
            VStack(spacing: 8) {
                HStack {
                    Text("الثلاثاء ٦ رجب ١٤٤٨").foregroundStyle(palette.textPrimary)
                    Spacer(minLength: 6)
                    Text("المغرب بعد ١:٢٨:١٤").foregroundStyle(palette.accentStrong)
                }
                .font(.footnote.weight(.semibold))
                HStack(spacing: 3) {
                    ForEach(Self.times, id: \.name) { time in
                        let next = time.name == "المغرب"
                        VStack(spacing: 2) {
                            Text(time.name).font(.caption.weight(.semibold))
                            Text(time.time).font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .foregroundStyle(next ? palette.accentStrong : palette.textPrimary)
                        .background(next ? palette.accentSoft : .clear,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .opacity(time.past ? 0.45 : 1)
                    }
                }
                HStack(spacing: 6) {
                    row("أذكار الصباح", done: true)
                    row("أذكار المساء", done: false)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    private func row(_ title: String, done: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Spacer(minLength: 2)
            if done {
                Image(systemName: "checkmark").font(.caption.bold())
            } else {
                Text("١٠ من ٢٤")
            }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .foregroundStyle(done ? palette.completed : palette.textPrimary)
        .background(done ? palette.completedSoft : palette.surfaceRaised,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// The adhkar ring on a Lock Screen: 10 of the 24 evening adhkar.
private struct AdhkarRingExample: View {
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 5)
            Circle()
                .trim(from: 0, to: 10.0 / 24.0)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("المساء").font(.caption2)
                Text("١٠ من ٢٤").font(.caption2.bold())
            }
            .foregroundStyle(.white)
            .minimumScaleFactor(0.6)
            .padding(8)
        }
        .frame(width: 72, height: 72)
        .padding(16)
        .background(LinearGradient(colors: [Color(red: 0.17, green: 0.24, blue: 0.4),
                                            Color(red: 0.04, green: 0.06, blue: 0.13)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
