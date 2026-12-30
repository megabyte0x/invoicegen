import InvoiceCore
@testable import InvoiceGenApp
import XCTest

/// The switch and the interval field of the invoice editor.
final class AutomaticGenerationSettingsTests: XCTestCase {
    private let now = AppFixtures.timestamp
    private let day: TimeInterval = 86_400

    func testSwitchingOnStartsTheWaitNow() {
        var settings = InvoiceAutoGenerationSettings.disabled
        settings.setEnabled(true, now: now)
        XCTAssertTrue(settings.isEnabled)
        XCTAssertEqual(settings.nextGenerationDate, now.addingTimeInterval(30 * day))
    }

    func testSwitchingOnAgainKeepsAWaitThatHasBegun() {
        let next = now.addingTimeInterval(3 * day)
        var settings = InvoiceAutoGenerationSettings(
            isEnabled: true,
            intervalDays: 30,
            nextGenerationDate: next
        )
        settings.setEnabled(true, now: now)
        XCTAssertEqual(settings.nextGenerationDate, next)

        settings.setEnabled(false, now: now)
        XCTAssertFalse(settings.isEnabled)
        XCTAssertEqual(settings.nextGenerationDate, next)
    }

    func testNewIntervalStartsTheWaitAgainOnlyWhileOn() {
        var settings = InvoiceAutoGenerationSettings.disabled
        let dateBefore = settings.nextGenerationDate
        settings.setIntervalDays(7, now: now)
        XCTAssertEqual(settings.nextGenerationDate, dateBefore)

        settings.setEnabled(true, now: now)
        settings.setIntervalDays(10, now: now)
        XCTAssertEqual(settings.nextGenerationDate, now.addingTimeInterval(10 * day))
    }
}
