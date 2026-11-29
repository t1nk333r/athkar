import Foundation

/// The keychain group ``PrayerWidgetStore`` shares between the app and the widget, from Info.plist's
/// `AthkarKeychainGroup`.
public enum WidgetKeychainGroup {
    /// `value` when it is a team-prefixed group, `TEAMID.<bundle ID>.shared`, with a ten-character Team ID of
    /// capital letters and digits; otherwise `nil`, for the default group. An unsigned build leaves the key empty, or
    /// without its `$(AppIdentifierPrefix)`, which is resolved only when signing.
    public static func shared(_ value: String?) -> String? {
        guard let value, let dot = value.firstIndex(of: "."), value[value.index(after: dot)...].hasSuffix(".shared")
        else { return nil }
        let team = value[..<dot]
        guard team.count == 10, team.allSatisfy({ ("A"..."Z").contains($0) || ("0"..."9").contains($0) }) else {
            return nil
        }
        return value
    }
}

#if canImport(Security)
import Security

/// Where the app leaves ``PrayerWidgetSnapshot`` for the widget extension: one generic-password keychain item.
///
/// A build signed with a team (the App Store job, plans/app-store-release.md) gives the app and the widget a shared
/// `keychain-access-groups` entry and names it in Info.plist's `AthkarKeychainGroup`; both then use that group. The
/// unsigned Feather build has no team, so the key is empty and both use their default access group: Feather is
/// expected to sign the extension with the app's own entitlements (claration/feather#723), so they read the same
/// default group, which only a Feather-signed install on a device shows (docs/agents/ios-linux.md). An App Group would
/// need a provisioning profile that names the group, and the wildcard profiles Feather signs with cannot.
///
/// The item is readable after the first unlock, so a locked phone's widget can read it, and never leaves the device:
/// it is not synchronized or restored to another phone.
public enum PrayerWidgetStore {
    public struct Failure: Error, Equatable {
        public let status: OSStatus
    }

    /// The group from Info.plist's `AthkarKeychainGroup`, read once.
    static let configuredGroup = WidgetKeychainGroup.shared(
        Bundle.main.object(forInfoDictionaryKey: "AthkarKeychainGroup") as? String)

    private static func item(group: String?) -> [String: Any] {
        var item: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "athkar.prayer-widget",
                                   kSecAttrAccount as String: "snapshot"]
        if let group { item[kSecAttrAccessGroup as String] = group }
        return item
    }

    /// Runs `operation` in the configured group, and again in the default group when there is none or the signature
    /// does not carry it (`errSecMissingEntitlement`). The app and the widget follow the same rule, so they agree.
    private static func inGroup(_ operation: ([String: Any]) -> OSStatus) -> OSStatus {
        if let group = configuredGroup {
            let status = operation(item(group: group))
            if status != errSecMissingEntitlement { return status }
        }
        return operation(item(group: nil))
    }

    /// `nil` when there is no snapshot, the keychain refuses, or the item holds another format.
    public static func load() -> PrayerWidgetSnapshot? {
        var result: CFTypeRef?
        let status = inGroup { item in
            var query = item
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            return SecItemCopyMatching(query as CFDictionary, &result)
        }
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return PrayerWidgetSnapshot.decoded(from: data)
    }

    /// Replaces the snapshot; `nil` deletes it.
    public static func save(_ snapshot: PrayerWidgetSnapshot?) throws {
        guard let snapshot else {
            let status = inGroup { SecItemDelete($0 as CFDictionary) }
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
            return
        }
        let values: [String: Any] = [
            kSecValueData as String: try snapshot.encoded(),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = inGroup { item in
            var status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(item.merging(values) { $1 } as CFDictionary, nil)
            }
            return status
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }
}
#endif
