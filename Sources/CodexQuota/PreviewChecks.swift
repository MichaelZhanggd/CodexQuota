import AppKit
import QuotaCore

/// Fixture-only smoke test. Directly deliver mouse events to the real
/// transparent input views. Never post input or read quota from the desktop.
@MainActor
func checkSyntheticInputs(host: NSView, window: NSWindow, model: AppModel) async throws {
    func descendants(_ v: NSView) -> [QuotaHitView] {
        (v as? QuotaHitView).map { [$0] } ?? v.subviews.flatMap(descendants)
    }
    func require(_ ok: Bool, _ description: String) throws {
        guard ok else { throw NSError(domain: "PreviewChecks", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: description]) }
    }
    func row(_ row: ResetRow) throws -> QuotaHitView {
        guard let view = descendants(host).first(where: { $0.row == row }) else {
            throw NSError(domain: "PreviewChecks", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing \(row.rawValue)"])
        }
        return view
    }
    func bounds(_ row: ResetRow) throws -> CGRect {
        let view = try rowView(row)
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
    // Separate function names avoid shadowing the row parameter.
    func rowView(_ value: ResetRow) throws -> QuotaHitView { try row(value) }
    func settle() async throws {
        try await Task.sleep(nanoseconds: 240_000_000)
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
    }
    func event(_ type: NSEvent.EventType, at point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: window.convertPoint(fromScreen: point),
                           modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func click(_ value: ResetRow) throws {
        let rect = try bounds(value), center = CGPoint(x: rect.midX, y: rect.midY)
        let point = window.convertPoint(fromScreen: center)
        guard let hit = host.hitTest(point) as? QuotaHitView, hit.row == value else {
            throw NSError(domain: "PreviewChecks", code: 3, userInfo: [NSLocalizedDescriptionKey: "Wrong hit for \(value.rawValue)"])
        }
        hit.mouseDown(with: event(.leftMouseDown, at: center))
        hit.mouseUp(with: event(.leftMouseUp, at: center))
    }
    let original = window.frame
    var screen = CGRect(x: original.minX - 1000, y: original.minY - 1000, width: 2000, height: 2000)
    var lifecycle = DrawerMonitorState()
    var installs = 0, removals = 0, shakes = 0, begins = 0, ends = 0
    model.onDrawerChange = {
        // Use the exact production geometry/state; no real global monitor
        // registration during an offscreen synthetic test.
        switch lifecycle.sync(expanded: model.drawer.isExpanded) {
        case .install: installs += 1
        case .remove: removals += 1
        case .none: break
        }
        let frame = DrawerGeometry.displayFrame(base: original, section: model.drawer.section, screen: screen)
        model.drawerPresentation = DrawerReveal.endpoint(section: model.drawer.section, base: original, screen: screen)
        window.setFrame(frame, display: true)
    }
    model.onLockedDrag = { shakes += 1 }
    model.onDragStart = { begins += 1 }; model.onDragEnd = { ends += 1 }
    defer {
        model.closeDrawer()
        model.onDrawerChange = nil; model.onLockedDrag = nil; model.onDragStart = nil; model.onDragEnd = nil
        model.isLockedToWindow = true
        window.setFrame(original, display: false)
    }
    func verifyHitTargets() throws {
        for value in [ResetRow.session, .weekly] {
            let rect = try bounds(value)
            for fraction: CGFloat in [0.1, 0.5, 0.9] {
                let point = window.convertPoint(fromScreen: CGPoint(x: rect.minX + rect.width * fraction, y: rect.midY))
                try require((host.hitTest(point) as? QuotaHitView)?.row == value, "Row hit region regressed")
            }
        }
    }
    let initialSession = try bounds(.session), initialWeekly = try bounds(.weekly)
    try verifyHitTargets()
    try click(.session); try await settle()
    try require(model.drawer.row == .session && window.frame.height == original.height + DrawerGeometry.height &&
                window.frame.minY == original.minY, "Inline Session did not open upward")
    let openSession = try bounds(.session), stillWeekly = try bounds(.weekly)
    try require(abs(openSession.minY - initialSession.minY - DrawerGeometry.height) < 1 &&
                abs(stillWeekly.minY - initialWeekly.minY) < 1, "Session / Weekly row positions incorrect")
    try verifyHitTargets()
    let detailPoint = window.convertPoint(fromScreen: CGPoint(x: openSession.midX, y: openSession.minY - DrawerGeometry.height / 2))
    try require(!(host.hitTest(detailPoint) is QuotaHitView), "Drawer was covered by a row input overlay")
    model.receiveDrawerInput(.insideClick)
    try require(model.drawer.row == .session, "Inside click closed drawer")
    try click(.weekly); try await settle()
    try require(model.drawer.row == .weekly && installs == 1 && removals == 0, "Switch stacked monitors or closed both rows")
    try verifyHitTargets()
    let openWeekly = try bounds(.weekly)
    try require(abs(openWeekly.minY - initialWeekly.minY - DrawerGeometry.height) < 1, "Weekly did not move upward")
    try click(.weekly); try await settle()
    try require(model.drawer.row == nil && window.frame == original && removals == 1, "Repeated click did not restore base")
    let closedWeekly = try bounds(.weekly)
    try require(abs(closedWeekly.minY - initialWeekly.minY) < 1, "Closed row did not return")
    let ax = try row(.session)
    try require(ax.accessibilityPerformPress() && model.drawer.row == .session, "AX did not open drawer")
    model.receiveDrawerInput(.outsideClick); try await settle()
    try require(model.drawer.row == nil && window.frame == original && installs == removals, "Outside click did not close drawer")
    for input in [DrawerInput.escape, .menu, .lostFocus] {
        try click(.session); try await settle()
        model.receiveDrawerInput(input); try await settle()
        try require(model.drawer.row == nil && window.frame == original, "Close input did not restore base")
    }
    try click(.session); try await settle()
    let session = try row(.session)
    let lockedRect = try bounds(.session)
    let lockedStart = CGPoint(x: lockedRect.midX, y: lockedRect.midY)
    session.mouseDown(with: event(.leftMouseDown, at: lockedStart))
    for dx in [4, 44, 0] {
        session.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: lockedStart.x + CGFloat(dx), y: lockedStart.y)))
    }
    session.mouseUp(with: event(.leftMouseUp, at: lockedStart))
    try require(shakes == 1 && begins == 0 && ends == 0 && model.drawer.row == nil && window.frame == original,
                "Locked drag did not close at original anchor exactly once")

    // Right-click after opening can have a point above the entire collapsed
    // window. The native menu must be captured before that coordinate space changes.
    guard let panel = window as? QuotaPanel else { throw NSError(domain: "PreviewChecks", code: 4) }
    var captured: [(NSMenu, CGPoint)] = []
    let presenter = PanelContextMenu()
    panel.onContextMenu = { point in
        presenter.show(model: model, at: point) { menu, point in captured.append((menu, point)) }
    }
    defer { panel.onContextMenu = nil }
    for value in [ResetRow.session, .weekly] {
        try click(value); try await settle()
        let rect = try bounds(value), center = CGPoint(x: rect.midX, y: rect.midY)
        let local = window.convertPoint(fromScreen: center)
        try require(local.y > original.height && (host.hitTest(local) as? QuotaHitView)?.row == value,
                    "Right-click regression fixture did not hit expanded top row")
        let right = event(.rightMouseDown, at: center)
        let forwarded = ResetDrawerMonitor.routeLocal(right, panel: panel, model: model)
        try require(forwarded === right && model.drawer.row == value && host.hitTest(local) is QuotaHitView,
                    "Local mouse monitor collapsed/rebased an undispatched context-menu event")
        panel.sendEvent(right)
        try require(model.drawer.row == nil && window.frame == original && captured.last?.1 == center,
                    "Native menu lost the original screen anchor or drawer remained open")
        let titles = captured.last?.0.items.map(\.title) ?? []
        try require(titles.contains("组件设置…") && titles.contains("立即刷新") && titles.contains("收起到菜单栏"),
                    "Native menu missing original actions")
        try await settle()
    }
    try click(.session); try await settle()
    let expanded = try bounds(.session)
    let controlPoint = CGPoint(x: expanded.midX, y: expanded.midY - DrawerGeometry.height / 2 - expanded.height / 2)
    let controlClick = NSEvent.mouseEvent(with: .leftMouseDown, location: window.convertPoint(fromScreen: controlPoint),
                                          modifierFlags: [.control], timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    let forwardedControl = ResetDrawerMonitor.routeLocal(controlClick, panel: panel, model: model)
    try require(forwardedControl === controlClick && model.drawer.row == .session, "Control-click was lost before menu dispatch")
    panel.sendEvent(controlClick)
    try require(model.drawer.row == nil && window.frame == original && captured.last?.1 == controlPoint,
                "Control-click on drawer did not open the native menu")
    try await settle()
    try click(.weekly); try await settle()
    let externalClick = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
                                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    try require(ResetDrawerMonitor.routeLocal(externalClick, panel: panel, model: model) === externalClick &&
                model.drawer.row == nil && window.frame == original && captured.count == 3,
                "External right click was intercepted or did not close")
    try await settle()
    // Both collapsed row menus and the native AX ShowMenu action must survive.
    let collapsedCenterRect = try bounds(.session)
    let collapsedCenter = CGPoint(x: collapsedCenterRect.midX, y: collapsedCenterRect.midY)
    model.isAttached = false; model.canAttach = false
    panel.sendEvent(event(.rightMouseDown, at: collapsedCenter))
    try require(captured.last?.1 == collapsedCenter && captured.count == 4 &&
                captured.last?.0.items.first(where: { $0.title == "吸附当前 Codex" })?.isEnabled == false,
                "Collapsed menu or unavailable attachment state regressed")
    model.isAttached = true; model.canAttach = true
    let axWeekly = try row(.weekly)
    try require(axWeekly.accessibilityPerformShowMenu() && captured.count == 5 &&
                captured.last?.0.items.first(where: { $0.title == "解除吸附" })?.isEnabled == true,
                "AX contextual menu or attached state regressed")
    print("PASS: expanded Session/Weekly native right-click menu, Control-click drawer, external pass-through, collapsed and AX menu")

    // Top clamp moves the displayed frame DOWN. Starting a real drag must
    // use the restored base, not that transient display origin.
    screen = CGRect(x: original.minX - 1000, y: original.minY - 1000, width: 2000, height: 1000 + original.height)
    model.isLockedToWindow = false
    model.toggleDrawer(.weekly); try await settle()
    try require(window.frame.minY == original.minY - DrawerGeometry.height, "Top clamp fixture invalid")
    let weekly = try row(.weekly), movedRect = try bounds(.weekly)
    let start = CGPoint(x: movedRect.midX, y: movedRect.midY)
    let end = CGPoint(x: start.x + 15, y: start.y + 8)
    weekly.mouseDown(with: event(.leftMouseDown, at: start))
    weekly.mouseDragged(with: event(.leftMouseDragged, at: end))
    weekly.mouseUp(with: event(.leftMouseUp, at: end))
    try require(begins == 1 && ends == 1 && model.drawer.row == nil && abs(window.frame.minX - original.minX - 15) < 1 &&
                abs(window.frame.minY - original.minY - 8) < 1 && window.frame.size == original.size,
                "Free drag used expanded or clamped origin instead of base")
    try require(installs == removals, "Monitor lifecycle remained active after close")
    print("PASS: inline row hit testing, upward layout/return, direct switch, focus/AX, locked/free drag, monitor lifetime and top clamp")
}
