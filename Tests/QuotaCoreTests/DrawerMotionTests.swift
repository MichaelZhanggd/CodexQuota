import XCTest
@testable import QuotaCore

final class DrawerMotionTests: XCTestCase {
    let base = CGRect(x: 600, y: 520, width: 296, height: 116)
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    func testOpeningClosingSamplesAndGeometry() {
        for section in [DrawerSection.reset(.session), .reset(.weekly), .settings] {
            var motion = DrawerMotion()
            let end = DrawerReveal.endpoint(section: section, base: base, screen: screen)
            let open = section == .settings ? 0.245 : 0.200
            let close = section == .settings ? 0.180 : 0.150
            motion.request(end, now: 0)
            XCTAssertTrue(motion.isAnimating)
            var last: CGFloat = -1
            for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
                motion.advance(now: t * open)
                let p = motion.presentation
                XCTAssertGreaterThanOrEqual(p.total, last)
                XCTAssertLessThanOrEqual(p.total, end.total)
                let frame = p.frame(base: base, screen: screen)
                XCTAssertEqual(frame.height - base.height, p.total, accuracy: 0.001)
                if section == .settings { XCTAssertEqual(frame.maxY, base.maxY, accuracy: 0.001) }
                else { XCTAssertEqual(frame.minY, base.minY, accuracy: 0.001) }
                if t > 0 && t < 1 { XCTAssertGreaterThan(p.total, last); XCTAssertLessThan(p.total, end.total) }
                last = p.total
            }
            XCTAssertEqual(motion.presentation, end)
            XCTAssertFalse(motion.isAnimating)
            motion.request(.closed, now: 1)
            last = end.total + 1
            for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
                motion.advance(now: 1 + t * close)
                XCTAssertLessThanOrEqual(motion.presentation.total, last)
                if t < 1 { XCTAssertGreaterThan(motion.presentation.total, 0) }
                last = motion.presentation.total
            }
            XCTAssertEqual(motion.presentation, .closed)
            XCTAssertFalse(motion.isAnimating)
        }
    }

    func testReverseFromLastPresentedAndRapidRequestsDoNotRestart() {
        var motion = DrawerMotion()
        let session = DrawerReveal.endpoint(section: .reset(.session), base: base, screen: screen)
        motion.request(session, now: 0)
        motion.advance(now: 0.05)
        let shown = motion.presentation
        motion.request(.closed, now: 0.056)
        XCTAssertEqual(motion.presentation, shown)
        motion.advance(now: 0.075)
        let reverse = motion.presentation
        motion.request(session, now: 0.08)
        XCTAssertEqual(motion.presentation, reverse)
        for i in 0..<10 {
            let now = 0.09 + Double(i) * 0.01
            motion.advance(now: now)
            let current = motion.presentation
            motion.request(i % 2 == 0 ? .closed : session, now: now)
            XCTAssertEqual(motion.presentation, current)
        }
        motion.request(session, now: 0.30)
        motion.advance(now: 1)
        XCTAssertEqual(motion.presentation, session)
        XCTAssertFalse(motion.isAnimating)
    }

    func testSameSideAndCrossDirectionTransitionsAndReduceMotion() {
        var motion = DrawerMotion()
        let session = DrawerReveal.endpoint(section: .reset(.session), base: base, screen: screen)
        let weekly = DrawerReveal.endpoint(section: .reset(.weekly), base: base, screen: screen)
        let settings = DrawerReveal.endpoint(section: .settings, base: base, screen: screen)
        motion.request(session, now: 0, immediate: true)
        motion.request(weekly, now: 1)
        for t in [0.0,0.05,0.1,0.15,0.2] {
            motion.advance(now: 1 + t)
            XCTAssertEqual(motion.presentation.total, 72, accuracy: 0.001)
        }
        XCTAssertEqual(motion.presentation, weekly)
        motion.request(settings, now: 2)
        motion.advance(now: 2.075)
        XCTAssertGreaterThan(motion.presentation.upper, 0)
        XCTAssertEqual(motion.presentation.settings, 0)
        motion.advance(now: 2.15)
        XCTAssertEqual(motion.presentation.total, 0, accuracy: 0.001)
        motion.advance(now: 2.21)
        XCTAssertEqual(motion.presentation.upper, 0)
        XCTAssertGreaterThan(motion.presentation.settings, 0)
        motion.request(session, now: 2.211, immediate: true)
        XCTAssertEqual(motion.presentation, session)
        XCTAssertFalse(motion.isAnimating)
    }

    func testUnchangedPollingDoesNotRestartAndBottomEdgeRetainsContentHeight() {
        var motion = DrawerMotion()
        let low = CGRect(x: 600, y: 50, width: 296, height: 116)
        let target = DrawerReveal.endpoint(section: .settings, base: low, screen: screen)
        XCTAssertEqual(target.settings, 160)
        motion.request(target, now: 0)
        for t in [0.05, 0.10, 0.15, 0.20, 0.245] {
            motion.request(target, now: t)
            motion.advance(now: t)
            XCTAssertEqual(motion.presentation.settingsContentHeight, 160)
            XCTAssertTrue(screen.contains(motion.presentation.frame(base: low, screen: screen)))
        }
        XCTAssertEqual(motion.presentation, target)
        XCTAssertFalse(motion.isAnimating)
        motion.request(.closed, now: 1)
        motion.advance(now: 1.09)
        XCTAssertGreaterThan(motion.presentation.settings, 0)
        XCTAssertEqual(motion.presentation.settingsContentHeight, 160)
        XCTAssertEqual(motion.presentation.frame(base: low.offsetBy(dx: 10, dy: 20), screen: screen).minX, 610)
        motion.advance(now: 2)
        XCTAssertEqual(motion.presentation, .closed)
    }
}
