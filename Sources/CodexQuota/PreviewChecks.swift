import AppKit

/// Fixture-only smoke test. Deliver synthetic events directly to the REAL
/// row input view in an offscreen window. Never post input to the user's desktop.
@MainActor
func checkSyntheticInputs(host: NSView, window: NSWindow, model: AppModel) throws {
    func descendants(_ v: NSView) -> [QuotaHitView] {
        (v as? QuotaHitView).map { [$0] } ?? v.subviews.flatMap(descendants)
    }
    func require(_ ok: Bool, _ description: String) throws {
        guard ok else { throw NSError(domain: "PreviewChecks", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: description]) }
    }
    let views = descendants(host)
    guard let session = views.first(where: { $0.row == .session }),
          let weekly = views.first(where: { $0.row == .weekly }) else {
        throw NSError(domain: "PreviewChecks", code: 2)
    }
    let original = window.frame
    let start = window.convertPoint(toScreen: session.convert(CGPoint(x: 10, y: 8), to: nil))
    func event(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: window.convertPoint(fromScreen: CGPoint(x: start.x + dx, y: start.y)),
                           modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    var clicks: [ResetRow] = [], shakes = 0, begins = 0, ends = 0
    model.onDetail = { row, _ in clicks.append(row) }
    model.onLockedDrag = { shakes += 1 }
    model.onDragStart = { begins += 1 }; model.onDragEnd = { ends += 1 }
    defer {
        model.onDetail = nil; model.onLockedDrag = nil; model.onDragStart = nil; model.onDragEnd = nil
        model.isLockedToWindow = true
        window.setFrame(original, display: false)
    }
    for view in [session, weekly] {
        view.mouseDown(with: event(.leftMouseDown, 0)); view.mouseUp(with: event(.leftMouseUp, 1))
    }
    try require(clicks == [.session, .weekly], "Click did not select the correct row")
    try require(weekly.accessibilityPerformPress() && clicks.last == .weekly, "Missing AX press")
    session.mouseDown(with: event(.leftMouseDown, 0))
    for dx in [4, 44, 0] { session.mouseDragged(with: event(.leftMouseDragged, CGFloat(dx))) }
    session.mouseUp(with: event(.leftMouseUp, 0))
    try require(shakes == 1 && begins == 0 && ends == 0 && clicks.count == 3 && window.frame == original,
                "Locked drag moved a window, clicked or repeated feedback")
    model.isLockedToWindow = false
    weekly.mouseDown(with: event(.leftMouseDown, 0))
    weekly.mouseDragged(with: event(.leftMouseDragged, 15)); weekly.mouseUp(with: event(.leftMouseUp, 15))
    try require(begins == 1 && ends == 1 && clicks.count == 3 && abs(window.frame.minX - original.minX - 15) < 1,
                "Free drag did not translate the window")
    print("PASS: synthetic AppKit row clicks, AX action, locked rejection and free drag")
}
