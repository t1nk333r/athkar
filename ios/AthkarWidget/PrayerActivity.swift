import ActivityKit
import AthkarCore
import SwiftUI
import WidgetKit

/// «عدّاد الصلاة» (iOS 26 and later): a prayer's Live Activity on the Lock Screen and in the Dynamic Island, which the
/// app schedules (`ActivityKitPrayerScheduler`). It counts down to the adhan, then, once iOS marks it stale at the
/// adhan, to the iqama (``PrayerActivityItem/phase(at:isStale:)``).
struct PrayerActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerActivityAttributes.self) { context in
            PrayerActivityCard(content: PrayerActivityContent(context.attributes.item, isStale: context.isStale))
        } dynamicIsland: { context in
            let content = PrayerActivityContent(context.attributes.item, isStale: context.isStale)
            let colors = WidgetColors(.dark)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(content.caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(content.name)
                            .font(.title2.bold())
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .arabic()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    PrayerActivityTimer(content: content)
                        .font(.title2.bold())
                        .foregroundStyle(colors.accent)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    PrayerActivityProgress(content: content, tint: colors.accent)
                        .arabic()
                }
            } compactLeading: {
                Text(content.name)
                    .font(.caption.bold())
                    .arabic()
            } compactTrailing: {
                PrayerActivityTimer(content: content)
                    .font(.caption.bold())
                    .foregroundStyle(colors.accent)
                    // A timer takes all the width it is offered, which would stretch the island.
                    .frame(maxWidth: 48)
            } minimal: {
                PrayerActivityTimer(content: content)
                    .font(.caption2.bold())
                    .foregroundStyle(colors.accent)
            }
            // The المواقيت tab (spec/routes.md), as the prayer widget opens.
            .widgetURL(URL(string: "athkar://prayers"))
            .keylineTint(colors.accent)
        }
    }
}

/// What the activity shows in one drawing.
struct PrayerActivityContent {
    let item: PrayerActivityItem
    let phase: PrayerActivityItem.Phase

    init(_ item: PrayerActivityItem, isStale: Bool, now: Date = Date()) {
        self.item = item
        phase = item.phase(at: now, isStale: isStale)
    }

    var name: String { PrayerWidgetView.name(item.prayer) }

    var caption: String {
        switch phase {
        case .adhan: "باقي على الأذان"
        case .iqama: "باقي على الإقامة"
        case .now: "الصلاة الحالية"
        }
    }

    /// Its whole stretch, so the bar drains evenly: from when it appeared to the adhan, then from the adhan to the
    /// iqama.
    var countdown: Countdown? {
        switch phase {
        case .adhan: Countdown(event: .adhan, from: item.start, now: item.start, to: item.adhan)
        case .iqama: item.iqama.map { Countdown(event: .iqama, from: item.adhan, now: item.adhan, to: $0) }
        case .now: nil
        }
    }

    /// «الأذان ٥:٠٨ م».
    var adhanLine: String { "الأذان \(time(item.adhan))" }
    /// «الإقامة ٥:١٨ م».
    var iqamaLine: String? { item.iqama.map { "الإقامة \(time($0))" } }

    /// As the prayer widget writes it: «٥:٠٣ م».
    private func time(_ instant: Date) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "ar-EG")).hour().minute()
        style.timeZone = TimeZone(identifier: item.zone) ?? .current
        return instant.formatted(style)
    }
}

/// The Lock Screen's card, which StandBy and a banner show too.
struct PrayerActivityCard: View {
    let content: PrayerActivityContent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = WidgetColors(colorScheme)
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(content.caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(content.name)
                        .font(.title.bold())
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
                PrayerActivityTimer(content: content)
                    .font(.largeTitle.bold())
                    .foregroundStyle(colors.accent)
            }
            PrayerActivityProgress(content: content, tint: colors.accent)
        }
        .padding(16)
        .arabic()
        .activityBackgroundTint(colors.paper)
        .activitySystemActionForegroundColor(colors.accent)
        .widgetURL(URL(string: "athkar://prayers"))
    }
}

/// The time left at the far end of its space, or «الآن» once nothing is left to count to.
struct PrayerActivityTimer: View {
    let content: PrayerActivityContent

    var body: some View {
        Group {
            if let countdown = content.countdown {
                countdown.timer
                    .monospacedDigit()
            } else {
                Text("الآن")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        // Laid out left to right, so that the digits keep their order in the Dynamic Island («5:23» was drawn «32:5»
        // there, research/widgets.md §2.8); leading is then the left, the far end of an Arabic line.
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.locale, Locale(identifier: "ar-EG"))
    }
}

/// The bar that drains to the adhan or the iqama, over both times.
struct PrayerActivityProgress: View {
    let content: PrayerActivityContent
    let tint: Color

    var body: some View {
        VStack(spacing: 6) {
            if let countdown = content.countdown {
                ProgressView(timerInterval: countdown.interval, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(tint)
            }
            HStack {
                Text(content.adhanLine)
                Spacer(minLength: 8)
                if let iqama = content.iqamaLine { Text(iqama) }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }
}

private extension View {
    /// Right to left with the app's digits, whatever the device's language.
    func arabic() -> some View {
        environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar-EG"))
    }
}
