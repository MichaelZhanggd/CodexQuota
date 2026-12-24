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

    func testCornerDetachReattachPreservesAnchorAcrossCyclesAndPersistence() throws {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let target = CGRect(x: 500, y: 60, width: 940, height: 780)
        let size = CGSize(width: 296, height: 116)
        let identity = AttachmentTargetID(processID: 123, launchDate: Date(timeIntervalSince1970: 100), windowID: 42)
        var anchor = Attachment(edge: .right, offset: 0)
        var memory = AttachmentMemory()
        let original = anchor.frame(target: target, size: size, screen: screen)
        XCTAssertEqual(original.origin, CGPoint(x: 1136, y: 724))
        for _ in 0..<4 {
            let free = memory.detach(anchor: anchor, from: original, target: target, targetID: identity, screen: screen)
            XCTAssertEqual(free.origin, CGPoint(x: 1096, y: 684))
            // The exact original regression: the free frame alone would guess top.
            XCTAssertEqual(Attachment.reattach(panel: free, target: target, screen: screen).edge, .top)
            // Simulate quitting/relaunching in free mode without a user drag.
            memory = try JSONDecoder().decode(AttachmentMemory.self, from: JSONEncoder().encode(memory))
            anchor = memory.reattach(panel: free, target: target, targetID: identity, screen: screen)
            XCTAssertEqual(anchor, Attachment(edge: .right, offset: 0))
            XCTAssertEqual(anchor.frame(target: target, size: size, screen: screen), original)
        }
    }

    func testDetachedAnchorInvalidatedByUserDragOrOtherTarget() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let target = CGRect(x: 500, y: 60, width: 940, height: 780)
        let identity = AttachmentTargetID(processID: 123, launchDate: Date(timeIntervalSince1970: 100), windowID: 42)
        let other = AttachmentTargetID(processID: 123, launchDate: identity.launchDate, windowID: 43)
        let reusedPID = AttachmentTargetID(processID: 123, launchDate: Date(timeIntervalSince1970: 200), windowID: 42)
        let anchor = Attachment(edge: .right, offset: 0)
        let original = anchor.frame(target: target, size: CGSize(width: 296, height: 116), screen: screen)
        let userMoved = CGRect(x: 170, y: 350, width: 296, height: 116)
        var memory = AttachmentMemory()
        _ = memory.detach(anchor: anchor, from: original, target: target, targetID: identity, screen: screen)
        memory.userMoved()
        let newAnchor = memory.reattach(panel: userMoved, target: target, targetID: identity, screen: screen)
        XCTAssertEqual(newAnchor.edge, .left)
        XCTAssertEqual(newAnchor.frame(target: target, size: userMoved.size, screen: screen).minY, 338)
        for current in [other, reusedPID] {
            _ = memory.detach(anchor: anchor, from: original, target: target, targetID: identity, screen: screen)
            XCTAssertEqual(memory.reattach(panel: userMoved, target: target, targetID: current, screen: screen), newAnchor)
        }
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
