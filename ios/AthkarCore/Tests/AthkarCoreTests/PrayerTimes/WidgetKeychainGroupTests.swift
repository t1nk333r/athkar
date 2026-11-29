import AthkarCore
import Testing

/// The shared keychain group is used only when signing resolved its team prefix (plans/app-store-release.md, slice 1).
struct WidgetKeychainGroupTests {
    @Test func aTeamPrefixedGroupIsShared() {
        #expect(WidgetKeychainGroup.shared("AB12CD34EF.org.example.athkar.shared") == "AB12CD34EF.org.example.athkar.shared")
    }

    /// The unsigned Feather build: the key is empty, unexpanded, or without a team prefix.
    @Test func anUnsignedBuildUsesTheDefaultGroup() {
        #expect(WidgetKeychainGroup.shared(nil) == nil)
        #expect(WidgetKeychainGroup.shared("") == nil)
        #expect(WidgetKeychainGroup.shared("local.dev.athkar.shared") == nil)
        #expect(WidgetKeychainGroup.shared(".local.dev.athkar.shared") == nil)
        #expect(WidgetKeychainGroup.shared("$(AppIdentifierPrefix)local.dev.athkar.shared") == nil)
    }

    @Test func aMalformedGroupUsesTheDefaultGroup() {
        #expect(WidgetKeychainGroup.shared("ab12cd34ef.org.example.athkar.shared") == nil, "lower-case team")
        #expect(WidgetKeychainGroup.shared("AB12CD34E.org.example.athkar.shared") == nil, "nine characters")
        #expect(WidgetKeychainGroup.shared("AB12CD34EF.org.example.athkar") == nil, "no .shared")
        #expect(WidgetKeychainGroup.shared("AB12CD34EF.shared") == nil, "no bundle ID")
    }
}
