import XCTest
@testable import QuotaCore

final class InteractionTests: XCTestCase {
    func testClickInsideSlopAndLockedDragOnlyOnce() {
        var press = QuotaPress()
        press.begin(at: .zero, locked: true)
        XCTAssertEqual(press.move(to: CGPoint(x: 2, y: 2)), .none)
        XCTAssertEqual(press.finish(), .click)
        press.begin(at: .zero, locked: true)
        XCTAssertEqual(press.move(to: CGPoint(x: 4, y: 0)), .shake)
        XCTAssertEqual(press.move(to: CGPoint(x: 6, y: 0)), .none)
        XCTAssertEqual(press.move(to: .zero), .none)
        XCTAssertEqual(press.finish(), .none)
    }

    func testFreeDragCommitsEvenAfterPointerReturns() {
        var press = QuotaPress()
        press.begin(at: CGPoint(x: -12, y: 8), locked: false)
        XCTAssertEqual(press.move(to: CGPoint(x: -16, y: 8)), .beginMove)
        XCTAssertEqual(press.move(to: CGPoint(x: -12, y: 8)), .move)
        XCTAssertEqual(press.finish(), .endMove)
        XCTAssertEqual(press.finish(), .none)
    }

    func testNudgeOnlyOnNewVerticalAttachment() {
        let target = CGRect(x: 400, y: 150, width: 700, height: 500)
        let screen = CGRect(x: 0, y: 0, width: 1800, height: 1000)
        let input = CGRect(x: 1130, y: 420, width: 296, height: 116)
        let first = Attachment.reattach(panel: input, target: target, screen: screen, nudgeDown: true)
        let anchored = first.frame(target: target, size: input.size, screen: screen)
        XCTAssertEqual(anchored.minY, 408)
        let free = first.detachedFrame(from: anchored, target: target, screen: screen)
        XCTAssertEqual(Attachment.reattach(panel: free, target: target, screen: screen, nudgeDown: false)
            .frame(target: target, size: input.size, screen: screen), anchored)
        let top = input.offsetBy(dx: -500, dy: 250)
        XCTAssertEqual(Attachment.reattach(panel: top, target: target, screen: screen, nudgeDown: true),
                       Attachment.reattach(panel: top, target: target, screen: screen))
    }

    func testCountdownUsesWindowDeadlineNotPollInterval() {
        let t = Date(timeIntervalSince1970: 10_000)
        XCTAssertEqual(ResetCountdown(deadline: nil, now: t), .unknown)
        XCTAssertEqual(ResetCountdown(deadline: .infinity, now: t), .unknown)
        XCTAssertEqual(ResetCountdown(deadline: 10_000, now: t), .waiting)
        XCTAssertEqual(ResetCountdown(deadline: 9_999, now: t), .waiting)
        XCTAssertEqual(ResetCountdown(deadline: 10_000.2, now: t), .remaining(1))
        XCTAssertEqual(ResetCountdown(deadline: 96_402, now: t), .remaining(86_402))
    }
}
