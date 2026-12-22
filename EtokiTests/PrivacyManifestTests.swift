import Foundation
import XCTest
@testable import Etoki

final class PrivacyManifestTests: XCTestCase {
    func testRequiredReasonAPIs() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(
            from: Data(contentsOf: url), format: nil) as? [String: Any])
        let types = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let expected = [
            "FileTimestamp": ["3B52.1", "C617.1"],
            "DiskSpace": ["E174.1"],
            "SystemBootTime": ["35F9.1"],
            "UserDefaults": ["CA92.1"],
        ]

        XCTAssertEqual(types.count, expected.count)
        for (category, reasons) in expected {
            let matches = types.filter {
                $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategory\(category)"
            }
            XCTAssertEqual(matches.count, 1, category)
            let entry = try XCTUnwrap(matches.first, category)
            let actualReasons = try XCTUnwrap(entry["NSPrivacyAccessedAPITypeReasons"] as? [String], category)
            XCTAssertEqual(actualReasons.sorted(), reasons, category)
        }
    }

    func testAnalyticsEntries() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(
            from: Data(contentsOf: url), format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertTrue((plist["NSPrivacyTrackingDomains"] as? [String] ?? []).isEmpty)

        let types = try XCTUnwrap(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        func entry(_ name: String) throws -> [String: Any] {
            let matches = types.filter { $0["NSPrivacyCollectedDataType"] as? String == "NSPrivacyCollectedDataType\(name)" }
            XCTAssertEqual(matches.count, 1, name)
            return try XCTUnwrap(matches.first)
        }
        let purpose = "NSPrivacyCollectedDataTypePurpose"
        let device = try entry("DeviceID")
        XCTAssertEqual(device["NSPrivacyCollectedDataTypeLinked"] as? Bool, true)
        XCTAssertEqual(device["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
        XCTAssertEqual(device["NSPrivacyCollectedDataTypePurposes"] as? [String], ["\(purpose)Analytics"])
        let interaction = try entry("ProductInteraction")
        XCTAssertEqual(interaction["NSPrivacyCollectedDataTypeLinked"] as? Bool, true)
        XCTAssertEqual(interaction["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
        XCTAssertEqual(Set(interaction["NSPrivacyCollectedDataTypePurposes"] as? [String] ?? []),
                       ["\(purpose)AppFunctionality", "\(purpose)Analytics"])
    }
}
