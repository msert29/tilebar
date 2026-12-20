import XCTest
@testable import TilebarCore

@MainActor
final class PermissionTransitionTests: XCTestCase {

    func testPermissionTransitionsWithoutRelaunch() {
        let service = PermissionService(autoObserveActivation: false)
        service.overrideStatus(.notDetermined, for: .calendar)
        service.overrideStatus(.denied, for: .reminders)

        XCTAssertFalse(service.areGranted([.calendar]))
        XCTAssertEqual(service.firstMissingPermission(in: [.calendar, .reminders]), .calendar)

        // Simulating user granting Calendar permission transitions immediately
        service.overrideStatus(.granted, for: .calendar)
        XCTAssertTrue(service.areGranted([.calendar]))
        XCTAssertEqual(service.firstMissingPermission(in: [.calendar, .reminders]), .reminders)

        // Granting Reminders completes both
        service.overrideStatus(.granted, for: .reminders)
        XCTAssertTrue(service.areGranted([.calendar, .reminders]))
        XCTAssertNil(service.firstMissingPermission(in: [.calendar, .reminders]))

        // Every permission has a valid System Settings deep link
        for perm in Permission.allCases {
            XCTAssertNotNil(perm.systemSettingsURL, "Missing System Settings URL for \(perm.rawValue)")
            XCTAssertFalse(perm.usedByWidgetsSummary.isEmpty)
        }
    }
}
