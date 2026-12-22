import Foundation
import XCTest

final class WidgetSnapshotStoreTests: XCTestCase {
    func testAppGroupContainerResolves() {
        XCTAssertNotNil(FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.Elias-Magdaleno.Manga-Reader"
        ))
    }
}
