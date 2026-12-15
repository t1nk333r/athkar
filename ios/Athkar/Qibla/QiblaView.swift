import AthkarCore
import SwiftUI

/// The القبلة tab: the Kaaba's direction from the stored location, on a live compass where the device has
/// one. The dial turns so its north follows the real north; the Kaaba mark sits at the Qibla bearing on it, and the fixed
/// pointer at the top is where the phone points. Without a compass (the simulator, some iPads) the dial stays north-up
/// and the bearing is given in degrees.
struct QiblaView: View {
    let prayer: PrayerTimesModel
    /// The global haptics setting, which the alignment haptic follows.
    let haptics: Bool
    let openPrayerTimes: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @State private var heading = DeviceHeading()
    @State private var alignmentHaptic = AlignmentHaptic()
    @State private var schedule = CompassSchedule()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let location = prayer.location {
                    let place = GeoCoordinates(latitude: location.latitude, longitude: location.longitude)
                    LocationChip(model: prayer)
                    compass(bearing: Qibla.bearing(from: place))
                    details(place)
                } else {
                    noLocation
                }
            }
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            run(schedule.appInBackground(scenePhase == .background))
            run(schedule.tabShown(true))
        }
        .task { await CityDirectory.shared.load() }
        .onDisappear { run(schedule.tabShown(false)) }
        // A heading from before the app left the foreground is stale: start again on return, but only on this tab
        // (CompassSchedule).
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                run(schedule.appInBackground(true))
            } else if phase == .active {
                run(schedule.appInBackground(false))
            }
        }
    }

    /// Starts or stops the compass as ``CompassSchedule`` says.
    private func run(_ start: Bool?) {
        switch start {
        case true?: heading.start()
        case false?: heading.stop()
        case nil: break
        }
    }

    // MARK: Compass

    private func compass(bearing: Double) -> some View {
        let reading = heading.reading
        let deviceHeading = reading.degrees ?? 0
        let facing = reading.facing(bearing: bearing)
        let aligned = facing == .aligned
        return VStack(spacing: 14) {
            ZStack {
                dial(bearing: bearing, heading: deviceHeading, aligned: aligned)
                // Where the phone points.
                Image(systemName: "arrowtriangle.up.fill")
                    .font(.title3)
                    .foregroundStyle(aligned ? palette.completed : palette.accentStrong)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .offset(y: -18)
            }
            .frame(width: 260, height: 260)
            .padding(.top, 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.spoken(bearing: bearing, heading: deviceHeading, facing: facing))
            .accessibilityIdentifier("qibla.compass")

            Text(Self.status(bearing: bearing, heading: deviceHeading, facing: facing))
                .font(.headline.weight(.bold))
                .foregroundStyle(aligned ? palette.completed : palette.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("qibla.status")
            Text(Self.note(reading.note(compassAvailable: heading.isAvailable)))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .qiblaCard(palette)
        // Facing also changes when the compass gains or loses confidence at the same angle.
        .onChange(of: facing) { _, now in
            if alignmentHaptic.update(now, haptics: haptics) { Haptics.shared.playCompletion() }
        }
    }

    private func dial(bearing: Double, heading: Double, aligned: Bool) -> some View {
        ZStack {
            Circle().fill(palette.surfaceRaised)
            // A thick ring in the accent, green once aligned.
            Circle().strokeBorder(aligned ? palette.completed : palette.accent, lineWidth: 8)
            ForEach(0..<72, id: \.self) { tick in
                Capsule()
                    .fill(tick % 18 == 0 ? palette.textPrimary : palette.textSecondary.opacity(tick % 2 == 0 ? 0.6 : 0.3))
                    .frame(width: tick % 18 == 0 ? 3 : 1.5, height: tick % 18 == 0 ? 14 : 8)
                    .offset(y: -112)
                    .rotationEffect(.degrees(Double(tick) * 5))
            }
            ForEach(Array(["ش", "ق", "ج", "غ"].enumerated()), id: \.offset) { index, letter in
                Text(letter)
                    .font(.subheadline.weight(.bold))
                    .fixedSize()
                    .foregroundStyle(index == 0 ? palette.accentStrong : palette.textSecondary)
                    .rotationEffect(.degrees(-Double(index) * 90 + heading))
                    .offset(y: -94)
                    .rotationEffect(.degrees(Double(index) * 90))
            }
            // The Qibla line from the centre to the Kaaba mark.
            Capsule()
                .fill(aligned ? palette.completed : palette.accentStrong)
                .frame(width: 3, height: 70)
                .offset(y: -35)
                .rotationEffect(.degrees(bearing))
            Image(systemName: "cube.fill")
                .font(.title2)
                .foregroundStyle(aligned ? palette.completed : palette.textPrimary)
                .rotationEffect(.degrees(-bearing + heading))
                .offset(y: -80)
                .rotationEffect(.degrees(bearing))
            Circle().fill(aligned ? palette.completed : palette.accentStrong).frame(width: 10, height: 10)
        }
        // North on the dial follows the real north as the phone turns.
        .rotationEffect(.degrees(-heading))
        // A compass is not mirrored for right-to-left: east stays on the right.
        .environment(\.layoutDirection, .leftToRight)
        .animation(.easeOut(duration: 0.2), value: heading)
    }

    private static func status(bearing: Double, heading: Double, facing: QiblaFacing) -> String {
        guard facing != .unknown else { return "القبلة على \(degrees(bearing)) من الشمال" }
        if facing == .aligned { return "أنت متجه إلى القبلة" }
        let offset = Qibla.offset(bearing: bearing, heading: heading)
        return offset > 0 ? "استدر يمينًا \(degrees(abs(offset)))" : "استدر يسارًا \(degrees(abs(offset)))"
    }

    private static func note(_ note: CompassNote) -> String {
        switch note {
        case .noCompass: "لا توجد بوصلة في هذا الجهاز. قِس الزاوية من الشمال باتجاه عقارب الساعة."
        case .waiting: "ضع الهاتف مستويًا وانتظر قليلًا حتى تعمل البوصلة."
        case .needsCalibration: "البوصلة تحتاج إلى معايرة. حرّك الهاتف في الهواء على شكل رقم ٨."
        case .magneticNorth:
            "الاتجاه من الشمال المغناطيسي وقد يختلف بضع درجات. اسمح بالموقع للتطبيق ليُحسب من الشمال الحقيقي."
        case .ready: "ضع الهاتف مستويًا وأبعده عن المعادن والمغناطيس."
        }
    }

    // MARK: Details

    private func details(_ place: GeoCoordinates) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            detailRow("اتجاه القبلة", "\(Self.degrees(Qibla.bearing(from: place))) من الشمال")
                .accessibilityIdentifier("qibla.bearing")
            Rule()
            detailRow("المسافة إلى الكعبة", Self.kilometres(Qibla.distanceKilometres(from: place)))
            Rule()
            detailRow("الموقع", prayer.location.map { CityDirectory.shared.name($0) }
                ?? PrayerDates.coordinates(place.latitude, place.longitude))
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 4)
        .qiblaCard(palette)
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(palette.textSecondary)
            Spacer(minLength: 8)
            Text(value).font(.subheadline.weight(.bold)).foregroundStyle(palette.textPrimary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: No location

    private var noLocation: some View {
        VStack(spacing: 12) {
            Text("حدّد موقعك لمعرفة اتجاه القبلة")
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.textPrimary)
            Text("يُستعمل الموقع نفسه الذي تُحسب منه مواقيت الصلاة، ولا يُرسل إلى أي جهة.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: openPrayerTimes) {
                Text("تحديد الموقع في أوقات الصلاة")
                    .pill(palette, prominent: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("qibla.setLocation")
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .qiblaCard(palette)
    }

    // MARK: Formatting

    /// «٢٤٣°».
    static func degrees(_ value: Double) -> String {
        ArabicFormat.number(Int(value.rounded()) % 360) + "°"
    }

    /// «٧٩٣ كم».
    static func kilometres(_ value: Double) -> String {
        value < 1 ? "أقل من ١ كم" : ArabicFormat.number(Int(value.rounded())) + " كم"
    }

    private static func spoken(bearing: Double, heading: Double, facing: QiblaFacing) -> String {
        guard facing != .unknown else { return "القبلة على \(degrees(bearing)) من الشمال باتجاه عقارب الساعة" }
        if facing == .aligned { return "أنت متجه إلى القبلة" }
        let offset = Qibla.offset(bearing: bearing, heading: heading)
        return "القبلة إلى \(offset > 0 ? "يمينك" : "يسارك") بـ\(degrees(abs(offset)))"
    }
}

private extension View {
    func qiblaCard(_ palette: Palette) -> some View {
        card(palette)
    }
}
