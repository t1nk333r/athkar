import AthkarCore
import SwiftUI

/// «المدن», opened from the location chip: the saved cities in the order they were added, the active one checked. A tap
/// makes a city active and closes the list; the times, the reminders and the lock-screen widget follow it. A swipe
/// deletes a city or renames it. «الموقع الحالي» asks for the device location once and keeps it as one city, moved by
/// each new fix; «إضافة مدينة» opens the manual entry (the bundled city list or coordinates).
struct CityListView: View {
    let model: PrayerTimesModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @Environment(AdhanPlayer.self) private var adhan: AdhanPlayer?
    @State private var showsAdd = false
    @State private var renaming: LocationProfile?
    @State private var showsRename = false
    @State private var name = ""
    private let directory = CityDirectory.shared

    var body: some View {
        NavigationStack {
            List {
                PageSection("المدن المحفوظة") {
                    ForEach(Array(model.cities.enumerated()), id: \.element.id) { index, city in
                        row(city, index: index)
                    }
                } footer: {
                    Text("تتبع المواقيتُ والتنبيهاتُ وأداةُ شاشة القفل المدينةَ المختارة. اسحب مدينة لحذفها أو تسميتها.")
                }
                PageSection {
                    Button {
                        Task { await model.locate() }
                    } label: {
                        HStack(spacing: 10) {
                            if model.isLocating {
                                ProgressView()
                            } else {
                                Image(systemName: "location.fill").foregroundStyle(palette.accentStrong)
                            }
                            Text("الموقع الحالي").foregroundStyle(palette.textPrimary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isLocating)
                    .accessibilityIdentifier("cities.current")
                    Button {
                        showsAdd = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus").foregroundStyle(palette.accentStrong)
                            Text("إضافة مدينة").foregroundStyle(palette.textPrimary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cities.add")
                } footer: {
                    if let problem = model.locationProblem {
                        Text(problem).accessibilityIdentifier("cities.problem")
                    } else {
                        Text("يُطلب الموقع الحالي مرة واحدة ويُحفظ على جهازك بدقة تقريبية، ولا يُرسل إلى أي جهة.")
                    }
                }
            }
            .pageList()
            .navigationTitle("المدن")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .accessibilityIdentifier("cities.done")
                }
            }
            .sheet(isPresented: $showsAdd) {
                ManualLocationView(title: "إضافة مدينة") { latitude, longitude, label in
                    model.setManualLocation(latitude: latitude, longitude: longitude, label: label)
                }
                .adhanBar(adhan)
                .environment(\.palette, palette)
            }
            // `presenting` holds the city for the buttons, whenever SwiftUI resets `showsRename`.
            .alert("تسمية المدينة", isPresented: $showsRename, presenting: renaming) { city in
                TextField("الاسم", text: $name)
                    .accessibilityIdentifier("cities.rename.field")
                Button("حفظ") {
                    model.rename(city, to: name)
                }
                .accessibilityIdentifier("cities.rename.save")
                Button("إلغاء", role: .cancel) {}
            } message: { _ in
                Text("اترك الاسم فارغًا ليظهر اسم أقرب مدينة.")
            }
        }
        .tint(palette.accentStrong)
        .task { await directory.load() }
    }

    private func row(_ city: LocationProfile, index: Int) -> some View {
        Button {
            model.activate(city)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(directory.name(city))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(detail(city))
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer(minLength: 8)
                if city.active {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.bold))
                        .foregroundStyle(palette.accentStrong)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(city.active ? "المختارة" : "")
        .accessibilityAddTraits(city.active ? .isSelected : [])
        .accessibilityIdentifier("cities.city.\(index)")
        // No full swipe: a city goes only with a tap on «حذف».
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                model.delete(city)
            } label: {
                Label("حذف", systemImage: "trash")
            }
            Button {
                name = city.label ?? ""
                renaming = city
                showsRename = true
            } label: {
                Label("تسمية", systemImage: "pencil")
            }
        }
    }

    /// Where the city came from, and its coordinates.
    private func detail(_ city: LocationProfile) -> String {
        let origin = switch city.source {
        case .device: "الموقع الحالي"
        case .manual: "إحداثيات يدوية"
        case .list: "من قائمة المدن"
        case .imported: "من نسخة احتياطية"
        }
        return origin + " · " + PrayerDates.coordinates(city.latitude, city.longitude)
    }
}
