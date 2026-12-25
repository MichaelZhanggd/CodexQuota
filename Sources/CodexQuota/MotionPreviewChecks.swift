import AppKit
import QuotaCore

/// Drive the production animator and actual NSHostingView/NSPanel offscreen,
/// with a deterministic clock. No event is posted to the desktop.
@MainActor
func checkMotionInputs(host: NSView, window: NSWindow, model: AppModel, directory: URL) async throws {
    let original = window.frame
    var base = original
    let spacious = CGRect(x: original.minX - 1000, y: original.minY - 1000, width: 2000, height: 2000)
    var screen = spacious
    var clock = 0.0
    let animator = DrawerAnimator(panel: window, model: model, automatic: false, reduceMotion: { false })
    model.onDrawerChange = { animator.update(base: base, screen: screen, now: clock) }
    model.onDrawerImmediate = { animator.update(base: base, screen: screen, now: clock, immediate: true) }
    defer {
        model.closeDrawer(immediate: true)
        model.onDrawerChange = nil; model.onDrawerImmediate = nil
        model.onLockedDrag = nil; model.onDragStart = nil; model.onDragEnd = nil
        model.isLockedToWindow = true
        window.setFrame(original, display: false)
    }

    func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw NSError(domain: "MotionPreview", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    }
    func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap(views) }
    func head(_ section: DrawerSection) throws -> NSView {
        if section == .settings, let view = views(host).compactMap({ $0 as? ContextHitView }).first { return view }
        if case .reset(let row) = section,
           let view = views(host).compactMap({ $0 as? QuotaHitView }).first(where: { $0.row == row }) { return view }
        throw NSError(domain: "MotionPreview", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing head \(section)"])
    }
    func rect(_ view: NSView) -> CGRect { window.convertToScreen(view.convert(view.bounds, to: nil)) }
    func heads() throws -> [CGRect] {
        try [rect(head(.reset(.session))), rect(head(.reset(.weekly))), rect(head(.settings))]
    }
    func settle() async throws {
        try await Task.sleep(nanoseconds: 45_000_000)
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
    }
    func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: window.convertPoint(fromScreen: point), modifierFlags: [],
                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func click(_ section: DrawerSection) throws {
        let view = try head(section)
        let r = rect(view), point = CGPoint(x: r.midX, y: r.midY)
        try require(host.hitTest(window.convertPoint(fromScreen: point)) === view, "Moving row did not receive hit")
        view.mouseDown(with: event(.leftMouseDown, point)); view.mouseUp(with: event(.leftMouseUp, point))
    }
    func verifySample() throws {
        let current = model.drawerPresentation
        let clips = views(host).compactMap { $0 as? any DrawerClipInspection }.filter { $0.clipVisibleHeight > 0.01 }
        let visible = clips.reduce(CGFloat.zero) { $0 + $1.clipVisibleHeight }
        try require(abs(window.frame.height - base.height - current.total) <= 1 &&
                    abs(visible - (window.frame.height - base.height)) <= 1,
                    "Window/sample/physical clip drift: \(window.frame.height - base.height) / \(current.total) / \(visible)")
        for clip in clips {
            try require(clip.clipFullHeight + 1 >= clip.clipVisibleHeight, "Drawer scaled content to clip")
            if clip.clipVisibleHeight < clip.clipFullHeight - 1 {
                try require(!clip.clipAcceptsInput, "Partially clipped native controls accepted input")
            }
            if !model.drawer.isExpanded { try require(!clip.clipAcceptsInput, "Retiring content remained interactive") }
        }
    }
    func tick(_ time: Double, reduced: Bool = false) async throws {
        clock = time; animator.tick(now: time, reduceMotion: reduced)
        try await settle(); try verifySample()
    }
    func capture(_ name: String) throws {
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw NSError(domain: "MotionPreview", code: 3) }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "MotionPreview", code: 3) }
        try data.write(to: directory.appendingPathComponent(name + ".png"))
    }

    let originalHeads = try heads()
    for (section, name, open, close) in [
        (DrawerSection.reset(.session), "session", 0.200, 0.150),
        (.reset(.weekly), "weekly", 0.200, 0.150),
        (.settings, "settings", 0.245, 0.180)
    ] {
        clock += 1
        let start = clock
        try click(section)
        try require(window.frame == base, "Opening started from a jumped frame")
        var actualHeights: [CGFloat] = []
        for percent in [0,25,50,75,100] {
            try await tick(start + open * Double(percent) / 100)
            let p = model.drawerPresentation
            let actual = try heads()
            let expectedDY: [CGFloat] = section == .settings ? [0,0,0] :
                (section == .reset(.session) ? [p.session,0,0] : [p.weekly,p.weekly,0])
            for i in 0..<3 {
                try require(abs(actual[i].minY - originalHeads[i].minY - expectedDY[i]) <= 1,
                            "Unrelated row drift \(name) \(percent) \(i)")
            }
            actualHeights.append(window.frame.height)
            if name != "weekly" { try capture("motion-\(name)-open-\(percent)") }
        }
        try require(Set(actualHeights).count >= 4 && !animator.isAnimating, "Opening lacked continuous window samples")
        let target = DrawerReveal.endpoint(section: section, base: base, screen: screen)
        try require(model.drawerPresentation == target, "Wrong settled endpoint")
        clock += 1
        let closing = clock
        try click(section)
        try require(model.drawerPresentation == target, "Exit removed content at close start")
        // No hit even in the interval before SwiftUI re-renders the exit.
        let exiting = views(host).compactMap { $0 as? any DrawerClipInspection }
        try require(exiting.allSatisfy { !$0.clipAcceptsInput }, "Exit input remained enabled before layout")
        for percent in [0,25,50,75,100] {
            try await tick(closing + close * Double(percent) / 100)
            if percent < 100 { try require(model.drawerPresentation.total > 0, "Exit content disappeared early") }
            if name != "weekly" { try capture("motion-\(name)-close-\(percent)") }
        }
        try require(window.frame == base && model.drawerPresentation == .closed && !animator.isAnimating,
                    "Motion did not settle and restore base")
        print("MOTION \(name) open frames \(actualHeights.map { String(format: "%.1f", $0) }.joined(separator: ","))")
    }

    clock += 1; let reverseStart = clock
    try click(.reset(.session)); try await tick(reverseStart + 0.05)
    let beforeReverse = window.frame
    try click(.reset(.session))
    try require(window.frame == beforeReverse, "Native reversal jumped")
    try await tick(clock + 0.025)
    let afterReverse = window.frame
    try click(.reset(.session))
    try require(window.frame == afterReverse, "Second reversal jumped")
    try await tick(clock + 1)

    // Same-side swap never collapses the entire window.
    clock += 1; let switchStart = clock
    try click(.reset(.weekly)); try await tick(switchStart + 0.1)
    try require(abs(window.frame.height - 188) <= 1 && model.drawerPresentation.session > 0 &&
                model.drawerPresentation.weekly > 0, "Same-side handover shrank the window")
    try await tick(switchStart + 0.200)
    clock += 1; let crossStart = clock
    try click(.settings)
    try await tick(crossStart + 0.075)
    try require(model.drawerPresentation.upper > 0 && model.drawerPresentation.settings == 0, "Opposite sides overlapped")
    try await tick(crossStart + 0.150)
    try require(window.frame == base, "Cross-side neutral anchor incorrect")
    try await tick(crossStart + 0.210)
    try require(model.drawerPresentation.upper == 0 && model.drawerPresentation.settings > 0, "Cross-side did not begin downward")
    // Moving the logical target during the motion keeps the current height,
    // with the whole frame derived from the updated base.
    let height = model.drawerPresentation.total
    base = base.offsetBy(dx: 20, dy: 10)
    animator.update(base: base, screen: screen, now: clock)
    try await settle()
    try require(model.drawerPresentation.total == height && window.frame.minX == base.minX, "Polling reset motion")
    try await tick(clock + 0.015, reduced: true)
    try require(!animator.isAnimating && model.drawerPresentation.settings == DrawerGeometry.settingsHeight, "Reduce Motion did not settle")

    // Drag from an in-progress setting exit: consuming the threshold must
    // restore B before applying the mouse delta.
    clock += 1; try click(.settings); try await tick(clock + 0.045)
    let row = try head(.reset(.session))
    let r = rect(row), point = CGPoint(x: r.midX, y: r.midY)
    let shifted = CGPoint(x: point.x + 12, y: point.y + 8)
    model.isLockedToWindow = false
    row.mouseDown(with: event(.leftMouseDown, point))
    row.mouseDragged(with: event(.leftMouseDragged, shifted))
    row.mouseUp(with: event(.leftMouseUp, shifted))
    try require(window.frame == base.offsetBy(dx: 12, dy: 8) && !animator.isAnimating && model.drawerPresentation == .closed,
                "Motion drag did not start from B")
    model.isLockedToWindow = true
    window.setFrame(original, display: false); base = original
    animator.update(base: base, screen: screen, now: clock, immediate: true)
    try await settle()

    // Bottom-edge motion must only retreat as much as each visible sample
    // requires, without deriving the logical anchor from that presented frame.
    screen = CGRect(x: original.minX - 1000, y: original.minY - 50, width: 2000, height: 325)
    clock += 1
    let edgeStart = clock
    try click(.settings)
    for percent in [25,50,75,100] {
        try await tick(edgeStart + 0.245 * Double(percent) / 100)
        let actual = try heads()
        let retreat = max(0, model.drawerPresentation.settings - 50)
        for i in 0..<3 {
            try require(abs(actual[i].minY - originalHeads[i].minY - retreat) <= 1,
                        "Bottom-edge moving header exceeded minimum retreat")
        }
        try require(screen.contains(window.frame), "Bottom-edge frame was not visible")
    }
    try require(model.drawerPresentation.settings == 160 && window.frame.maxY == base.maxY + 110,
                "Minimum settings viewport changed")
    model.closeDrawer(immediate: true); try await settle()
    try require(window.frame == base, "Edge presentation mutated base")
    screen = spacious

    // Verify the real RunLoop timer path (not a claim about displayed fps).
    let live = DrawerAnimator(panel: window, model: model, reduceMotion: { false })
    model.onDrawerChange = { live.update(base: base, screen: screen) }
    model.onDrawerImmediate = { live.update(base: base, screen: screen, immediate: true) }
    try click(.reset(.session))
    try await Task.sleep(nanoseconds: 90_000_000)
    try require(model.drawerPresentation.total > 0, "Real timer never advanced")
    try await Task.sleep(nanoseconds: 350_000_000)
    try require(!live.isAnimating && model.drawerPresentation.session == 72, "Real timer failed to finish")
    model.closeDrawer(immediate: true)
    try await settle()
    try require(window.frame == original && model.drawerPresentation == .closed && !live.isAnimating, "Real timer failed to cancel")
    print("PASS: production motion window/clip samples, screen-space row anchors, retiring input, reversal, direct/cross switch, moving target, Reduce Motion, drag and real RunLoop timer")
}
