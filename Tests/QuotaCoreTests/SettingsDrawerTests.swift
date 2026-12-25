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
        XCTAssertEqual(limited.height, 300)
        XCTAssertTrue(short.contains(limited))
        XCTAssertEqual(DrawerGeometry.displayFrame(base: base, section: nil, screen: short), base)
        XCTAssertEqual(DrawerGeometry.displayFrame(base: base, section: .reset(.weekly), screen: short).height, 188)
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
