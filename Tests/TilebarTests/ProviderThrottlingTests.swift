import XCTest
@testable import TilebarCore

final class ProviderThrottlingTests: XCTestCase {

    func testSubscriberCountingStartsAndStopsPolling() {
        let ctrl = ProviderThrottleController(minInterval: 300)
        XCTAssertFalse(ctrl.isActive)

        // First subscriber activates polling
        XCTAssertTrue(ctrl.subscribe("tile-1"))
        XCTAssertTrue(ctrl.isActive)

        // Second subscriber keeps active without redundant transition
        XCTAssertFalse(ctrl.subscribe("tile-2"))
        XCTAssertEqual(ctrl.subscriberCount, 2)

        // Removing first subscriber stays active
        XCTAssertFalse(ctrl.unsubscribe("tile-1"))
        XCTAssertTrue(ctrl.isActive)

        // Removing last subscriber stops polling
        XCTAssertTrue(ctrl.unsubscribe("tile-2"))
        XCTAssertFalse(ctrl.isActive)
    }

    func testSleepAndHiddenPauseAndMinIntervalThrottling() {
        let ctrl = ProviderThrottleController(minInterval: 600) // 10 min
        _ = ctrl.subscribe("stripe-widget")

        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertTrue(ctrl.shouldRefresh(key: "Stripe", now: t0))
        ctrl.recordRefresh(key: "Stripe", at: t0)

        // 5 minutes later should be throttled
        XCTAssertFalse(ctrl.shouldRefresh(key: "Stripe", now: t0.addingTimeInterval(300)))
        // 10 minutes later allowed
        XCTAssertTrue(ctrl.shouldRefresh(key: "Stripe", now: t0.addingTimeInterval(600)))

        // Display sleep / hidden dock pauses all refreshes
        _ = ctrl.setGloballyPaused(true)
        XCTAssertFalse(ctrl.isActive)
        XCTAssertFalse(ctrl.shouldRefresh(key: "Stripe", now: t0.addingTimeInterval(3600)))

        // Wake resumes
        _ = ctrl.setGloballyPaused(false)
        XCTAssertTrue(ctrl.isActive)
        XCTAssertTrue(ctrl.shouldRefresh(key: "Stripe", now: t0.addingTimeInterval(3600)))
    }
}
