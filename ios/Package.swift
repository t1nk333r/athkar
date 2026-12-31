// swift-tools-version: 6.2
import Foundation
import PackageDescription

// SDK mode is compile-only. The runner populates Resources in its isolated source snapshot.
let sdkBuild = ProcessInfo.processInfo.environment["ATHKAR_LINUX_SDK_BUILD"] == "1"
let core: Target.Dependency = .product(name: "AthkarCore", package: "AthkarCore")
let crypto: Target.Dependency = .product(name: "Crypto", package: "swift-crypto")

let package = Package(
    name: "AthkarNativeVerification",
    platforms: [.iOS(.v17)],
    dependencies: [
        .package(path: "AthkarCore"),
        // 5.0.1 requires Swift 6.2; the installed Linux toolchain is Swift 6.4.
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "5.0.1"),
    ],
    targets: sdkBuild ? [
        .executableTarget(
            name: "Athkar", dependencies: [core], path: "Athkar",
            exclude: ["Info.plist", "Athkar.entitlements", "PrivacyInfo.xcprivacy"],
            resources: [.copy("Assets.xcassets"), .process("Resources")]
        ),
        // The lock-screen widget extension, which tools/ios-linux-ipa.sh embeds in PlugIns. Xcode links an app
        // extension to start at Foundation's _NSExtensionMain, which finds the @main WidgetBundle itself.
        .executableTarget(
            name: "AthkarWidget", dependencies: [core], path: "AthkarWidget",
            exclude: ["Info.plist", "AthkarWidget.entitlements"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]
        ),
        .testTarget(name: "AthkarTests", dependencies: ["Athkar", core], path: "AthkarTests"),
    ] : [
        .target(
            name: "AthkarModels", dependencies: [core, crypto], path: "Athkar",
            exclude: ["App/AppModel.swift", "Assets.xcassets", "AthkarApp.swift", "Deck/DeckCardView.swift",
                      "Deck/DeckIndexView.swift", "Deck/SectionChips.swift", "Tasbih/TasbihView.swift",
                      "Tasbih/TasbihSheets.swift",
                      "Deck/DeckView.swift", "Design/Corner.swift", "Design/Palette.swift", "Design/ReadingMetrics.swift",
                      "DeviceLocation.swift", "Info.plist", "Athkar.entitlements", "PrivacyInfo.xcprivacy", "Platform", "Prayer", "Qibla/DeviceHeading.swift",
                      "Qibla/QiblaView.swift", "Reminders/ReminderNotifications.swift", "Reminders/ReminderViews.swift",
                      "Reminders/AdhanPlayer.swift",
                      "Reminders/BackgroundRefresh.swift", "Reminders/DiagnosticsView.swift",
                      "Screens", "Tracker/TrackerCalendarView.swift", "Transfer/TransferImportView.swift", "Transfer/QRScanner.swift",
                      "Backup/BackupExportView.swift", "About/AboutView.swift", "About/PrivacyView.swift"],
            sources: ["Deck/DeckModel.swift", "Deck/AdhkarDeckModel.swift", "Deck/RuqyahDeckModel.swift",
                      "Deck/SuwarDeckModel.swift", "Deck/ReadingDeckModel.swift",
                      "Deck/AfterPrayerDeckModel.swift", "Deck/OccasionDeckModel.swift",
                      "Tasbih/TasbihText.swift",
                      "Tasbih/TasbihModel.swift",
                      "Design/ArabicFormat.swift", "Content/BundledContent.swift", "App/TestHooks.swift",
                      "OneShotLocationRequest.swift", "App/SettingsModel.swift", "Qibla/HeadingReading.swift",
                      "Reminders/ReminderModel.swift", "Reminders/DiagnosticsReport.swift", "App/DayRollover.swift",
                      "Transfer/TransferImportModel.swift", "Tracker/CalendarModel.swift",
                      "Tracker/TrackerText.swift", "App/AppRoute.swift", "Backup/BackupExportModel.swift",
                      "About/AboutReport.swift"]
        ),
        .testTarget(name: "AthkarPortableTests", dependencies: ["AthkarModels", core, crypto],
                    path: "AthkarPortableTests"),
    ]
)
