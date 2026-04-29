import XCTest
@testable import YLSCodeMonitorCore

final class AppearancePreferenceTests: XCTestCase {
    func testDecodesStoredAppearancePreferenceWithSystemFallback() {
        XCTAssertEqual(AppearancePreference(storedValue: "system"), .system)
        XCTAssertEqual(AppearancePreference(storedValue: "light"), .light)
        XCTAssertEqual(AppearancePreference(storedValue: "dark"), .dark)
        XCTAssertEqual(AppearancePreference(storedValue: "unknown"), .system)
        XCTAssertEqual(AppearancePreference(storedValue: nil), .system)
    }

    func testPersistsAppearancePreferenceRawValues() {
        XCTAssertEqual(AppearancePreference.system.storedValue, "system")
        XCTAssertEqual(AppearancePreference.light.storedValue, "light")
        XCTAssertEqual(AppearancePreference.dark.storedValue, "dark")
        XCTAssertEqual(AppearancePreference.dark.displayName, "深色")
    }
}
