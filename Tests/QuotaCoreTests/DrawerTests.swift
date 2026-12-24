import XCTest
@testable import QuotaCore

final class DrawerTests: XCTestCase {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let base = CGRect(x: 920, y: 340, width: 296, height: 116)

    func testSelectionTogglesAndSwitchesWithoutIntermediateClose() {
        var state = ResetDrawerState()
        XCTAssertNil(state.row)
        state.toggle(.session)
        XCTAssertEqual(state.row, .session)
        state.toggle(.weekly)
        XCTAssertEqual(state.row, .weekly)
        state.toggle(.weekly)
        XCTAssertNil(state.row)
        state.toggle(.session)
        state.close()
        XCTAssertNil(state.row)
    }

    func testBottomAnchorAndNoDriftOnRepeats() {
        var state = ResetDrawerState()
        for _ in 0..<10 {
            for row in [ResetRow.session, .weekly] {
                state.toggle(row)
                let frame = DrawerGeometry.displayFrame(base: base, expanded: state.row != nil, screen: screen)
                XCTAssertEqual(frame, CGRect(x: 920, y: 340, width: 296, height: 188))
                XCTAssertEqual(base.minY, frame.minY)
                state.toggle(row)
                XCTAssertEqual(DrawerGeometry.displayFrame(base: base, expanded: state.row != nil, screen: screen), base)
            }
        }
    }

    func testTopEdgeAndNegativeCoordinateScreens() {
        let negative = CGRect(x: -1440, y: -300, width: 1440, height: 900)
        let atTop = CGRect(x: -312, y: 484, width: 296, height: 116)
        let frame = DrawerGeometry.displayFrame(base: atTop, expanded: true, screen: negative)
        XCTAssertEqual(frame, CGRect(x: -312, y: 412, width: 296, height: 188))
        XCTAssertTrue(negative.contains(frame))
        XCTAssertEqual(DrawerGeometry.displayFrame(base: atTop, expanded: false, screen: negative), atTop)
    }

    func testAttachedEdgesRecomputeBaseWhenTargetMovesAndResizes() {
        let target = CGRect(x: 400, y: 120, width: 600, height: 600)
        for edge in [Attachment.Edge.left, .right, .top, .bottom] {
            let attachment = Attachment(edge: edge, offset: 25)
            var logical = attachment.frame(target: target, size: base.size, screen: screen)
            let first = DrawerGeometry.displayFrame(base: logical, expanded: true, screen: screen)
            XCTAssertTrue(screen.contains(first))
            let changed = CGRect(x: 300, y: 100, width: 640, height: 610)
            logical = attachment.frame(target: changed, size: base.size, screen: screen)
            let second = DrawerGeometry.displayFrame(base: logical, expanded: true, screen: screen)
            XCTAssertTrue(screen.contains(second))
            XCTAssertEqual(DrawerGeometry.displayFrame(base: logical, expanded: false, screen: screen), logical)
            XCTAssertEqual(logical.size, base.size)
        }
    }

    func testRowReadsOnlyItsSelectedBucketAndDeadline() throws {
        let snapshot = try QuotaSnapshot.decode(Data(#"{"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":20,"resetsAt":10600},"secondary":{"usedPercent":30,"resetsAt":20000}},"other":{"primary":{"usedPercent":44},"secondary":{"usedPercent":12,"resetsAt":9999}}}}"#.utf8))
        let now = Date(timeIntervalSince1970: 10000)
        let codex = snapshot.buckets.first { $0.id == "codex" }
        let other = snapshot.buckets.first { $0.id == "other" }
        XCTAssertEqual(ResetCountdown(deadline: ResetRow.session.window(in: codex)?.resetsAt, now: now), .remaining(600))
        XCTAssertEqual(ResetCountdown(deadline: ResetRow.weekly.window(in: codex)?.resetsAt, now: now), .remaining(10000))
        XCTAssertEqual(ResetCountdown(deadline: ResetRow.session.window(in: other)?.resetsAt, now: now), .unknown)
        XCTAssertEqual(ResetCountdown(deadline: ResetRow.weekly.window(in: other)?.resetsAt, now: now), .waiting)
        XCTAssertNil(ResetRow.session.window(in: nil))
    }

    func testLocalInputCloseDecisionAndMonitoringIdempotence() {
        XCTAssertFalse(DrawerInput.insideClick.shouldClose)
        XCTAssertFalse(DrawerInput.otherKey.shouldClose)
        for input in [DrawerInput.outsideClick, .menu, .escape, .lostFocus] {
            XCTAssertTrue(input.shouldClose)
        }
        var lifecycle = DrawerMonitorState()
        XCTAssertEqual(lifecycle.sync(expanded: false), .none)
        XCTAssertEqual(lifecycle.sync(expanded: true), .install)
        XCTAssertEqual(lifecycle.sync(expanded: true), .none)
        XCTAssertEqual(lifecycle.sync(expanded: false), .remove)
        XCTAssertEqual(lifecycle.sync(expanded: false), .none)
    }
}
