import XCTest
@testable import QuotaCore

final class SettingsDrawerTests: XCTestCase {
    func testThreeSectionsSwitchAtomicallyAndToggleClosed() {
        var state = ResetDrawerState()
        state.toggle(.session)
        XCTAssertEqual(state.section, .reset(.session))
        state.toggleSettings()
        XCTAssertEqual(state.section, .settings)
        XCTAssertNil(state.row)
        state.toggle(.weekly)
        XCTAssertEqual(state.section, .reset(.weekly))
        state.openSettings()
        state.openSettings()
        XCTAssertEqual(state.section, .settings)
        state.toggleSettings()
        XCTAssertNil(state.section)
    }

    func testSettingsHeightLimitAndUnchangedBaseOnScreens() {
        let base = CGRect(x: -400, y: 440, width: 296, height: 116)
        let tall = CGRect(x: -1440, y: -300, width: 1440, height: 900)
        let expanded = DrawerGeometry.displayFrame(base: base, section: .settings, screen: tall)
        XCTAssertEqual(expanded.height, 564)
        XCTAssertTrue(tall.contains(expanded))
        let short = CGRect(x: -1440, y: 300, width: 1440, height: 300)
        let limited = DrawerGeometry.displayFrame(base: base, section: .settings, screen: short)
        XCTAssertEqual(limited.height, 276)
        XCTAssertEqual(limited.minY, short.minY)
        XCTAssertEqual(limited.maxY, base.maxY + 20)
        XCTAssertTrue(short.contains(limited))
        XCTAssertEqual(DrawerGeometry.displayFrame(base: base, section: nil, screen: short), base)
        XCTAssertEqual(DrawerGeometry.displayFrame(base: base, section: .reset(.weekly), screen: short).height, 188)
    }

    func testSettingsDirectionAtBottomSpaceAndThresholds() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 1000)
        for (free, added, shift): (CGFloat, CGFloat, CGFloat) in [(600,448,0), (448,448,0), (250,250,0), (160,160,0),
                                                                (159,160,1), (50,160,110), (0,160,160)] {
            let base = CGRect(x: 920, y: free, width: 296, height: 116)
            for _ in 0..<5 {
                let settings = DrawerGeometry.displayFrame(base: base, section: .settings, screen: screen)
                XCTAssertEqual(DrawerGeometry.addedHeight(base: base, section: .settings, screen: screen), added)
                XCTAssertEqual(settings, CGRect(x: base.minX, y: max(0, free - added), width: 296, height: 116 + added))
                XCTAssertEqual(settings.maxY, base.maxY + shift)
                XCTAssertTrue(screen.contains(settings))
                for row in [ResetRow.session, .weekly] {
                    let reset = DrawerGeometry.displayFrame(base: base, section: .reset(row), screen: screen)
                    XCTAssertEqual(reset, CGRect(origin: base.origin, size: CGSize(width: 296, height: 188)))
                }
                XCTAssertEqual(DrawerGeometry.displayFrame(base: base, section: nil, screen: screen), base)
            }
        }
    }

    func testSettingsShortAndNegativeScreenLimitsAndResetTopClamp() {
        let screen = CGRect(x: -1440, y: -500, width: 1440, height: 250)
        let base = CGRect(x: -320, y: -475, width: 296, height: 116)
        let settings = DrawerGeometry.displayFrame(base: base, section: .settings, screen: screen)
        XCTAssertEqual(settings, CGRect(x: -320, y: -500, width: 296, height: 250))
        XCTAssertEqual(settings.maxY - base.maxY, 109)
        let noRoom = CGRect(x: -1440, y: -500, width: 1440, height: 116)
        let collapsed = CGRect(x: -320, y: -500, width: 296, height: 116)
        XCTAssertEqual(DrawerGeometry.displayFrame(base: collapsed, section: .settings, screen: noRoom), collapsed)
        let top = CGRect(x: -320, y: -366, width: 296, height: 116)
        for row in [ResetRow.session, .weekly] {
            XCTAssertEqual(DrawerGeometry.displayFrame(base: top, section: .reset(row), screen: screen),
                           CGRect(x: -320, y: -438, width: 296, height: 188))
        }
    }

    func testDownwardSettingsRecomputeFromCurrentAttachmentOnAllEdges() {
        let screen = CGRect(x: -1800, y: -200, width: 1800, height: 1100)
        let first = CGRect(x: -1300, y: 100, width: 750, height: 650)
        let second = first.offsetBy(dx: 90, dy: -70)
        for edge in [Attachment.Edge.left, .right, .top, .bottom] {
            let attachment = Attachment(edge: edge, offset: 35)
            for target in [first, second] {
                let base = attachment.frame(target: target, size: CGSize(width: 296, height: 116), screen: screen)
                let free = base.minY - screen.minY
                let settings = DrawerGeometry.displayFrame(base: base, section: .settings, screen: screen)
                XCTAssertEqual(settings.minX, base.minX)
                XCTAssertEqual(settings.maxY, base.maxY + max(0, 160 - free))
                XCTAssertEqual(DrawerGeometry.displayFrame(base: base, section: nil, screen: screen), base)
                XCTAssertTrue(screen.contains(settings))
            }
        }
    }

    func testNativeMenuTrackingProtectsTransientEventsButDefersRealExternalDismissal() {
        var guardState = SettingsMenuProtection()
        guardState.begin()
        guardState.begin()
        XCTAssertFalse(guardState.shouldClose(for: .escape))
        XCTAssertFalse(guardState.shouldClose(for: .lostFocus))
        XCTAssertFalse(guardState.shouldClose(for: .outsideClick))
        XCTAssertFalse(guardState.shouldClose(for: .externalClick))
        XCTAssertFalse(guardState.end())
        XCTAssertTrue(guardState.end())
        XCTAssertFalse(guardState.isTracking)
        XCTAssertTrue(guardState.shouldClose(for: .outsideClick))
        guardState.begin()
        XCTAssertFalse(guardState.shouldClose(for: .escape))
        XCTAssertFalse(guardState.end())
        XCTAssertTrue(guardState.shouldClose(for: .escape))
        guardState.begin()
        XCTAssertFalse(guardState.shouldClose(for: .appChanged))
        XCTAssertTrue(guardState.end())
        guardState.begin()
        guardState.reset()
        XCTAssertFalse(guardState.end())
    }

    func testSettingsMovementUsesOnlyCollapsedBase() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let target = CGRect(x: 300, y: 400, width: 700, height: 450)
        let size = CGSize(width: 296, height: 116)
        let identity = AttachmentTargetID(processID: 1, launchDate: nil, windowID: 42)
        let anchor = Attachment(edge: .right, offset: 25)
        let base = anchor.frame(target: target, size: size, screen: screen)
        var memory = AttachmentMemory()
        for _ in 0..<5 {
            let visible = DrawerGeometry.displayFrame(base: base, section: .settings, screen: screen)
            XCTAssertNotEqual(visible, base)
            let free = memory.detach(anchor: anchor, from: base, target: target, targetID: identity, screen: screen)
            let restored = memory.reattach(panel: free, target: target, targetID: identity, screen: screen)
            XCTAssertEqual(restored, anchor)
            XCTAssertEqual(DrawerGeometry.displayFrame(base: restored.frame(target: target, size: size, screen: screen), section: nil, screen: screen), base)
        }
    }
}
