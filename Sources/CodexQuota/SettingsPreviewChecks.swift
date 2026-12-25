import AppKit
import ServiceManagement
import QuotaCore

@MainActor
func checkSettingsInputs(host: NSView, window: NSWindow, model: AppModel, defaults: UserDefaults,
                         setLoginFixture: (SMAppService.Status) -> Void,
                         systemActionCounts: () -> (Int, Int)) async throws {
    func require(_ ok: Bool, _ message: String) throws {
        guard ok else { throw NSError(domain: "SettingsPreview", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    }
    func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap(views) }
    func find<T: NSView>(_ type: T.Type, label: String? = nil) throws -> T {
        guard let view = views(host).compactMap({ $0 as? T }).first(where: { label == nil || $0.accessibilityLabel() == label }) else {
            throw NSError(domain: "SettingsPreview", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing \(type) \(label ?? "")"])
        }
        return view
    }
    func headRects() throws -> [CGRect] {
        let rows = views(host).compactMap { $0 as? QuotaHitView }
        guard let session = rows.first(where: { $0.row == .session }),
              let weekly = rows.first(where: { $0.row == .weekly }) else {
            throw NSError(domain: "SettingsPreview", code: 8, userInfo: [NSLocalizedDescriptionKey: "Missing quota heads"])
        }
        let context: ContextHitView = try find(ContextHitView.self)
        return [session, weekly, context].map { window.convertToScreen($0.convert($0.bounds, to: nil)) }
    }
    func requireHeads(_ expected: [CGRect], dy: [CGFloat]) throws {
        let actual = try headRects()
        for (i, rect) in actual.enumerated() {
            let moved = expected[i].offsetBy(dx: 0, dy: dy[i])
            try require(rect == moved, "Header \(i) moved incorrectly: \(rect) / \(moved)")
        }
    }
    func settle() async throws {
        try await Task.sleep(nanoseconds: 220_000_000)
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
    }
    func click(_ view: NSView) throws {
        let point = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        try require(host.hitTest(point) === view, "Wrong native row hit")
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
        }
    }
    func action(_ control: NSControl) throws {
        guard let selector = control.action else { throw NSError(domain: "SettingsPreview", code: 3) }
        try require(NSApp.sendAction(selector, to: control.target, from: control), "Native control target/action failed")
    }
    func select(_ label: String, _ id: String) throws {
        let popup: SettingsPopUpButton = try find(SettingsPopUpButton.self, label: label)
        guard let item = popup.itemArray.first(where: { ($0.representedObject as? String) == id && $0.isEnabled }) else {
            throw NSError(domain: "SettingsPreview", code: 4, userInfo: [NSLocalizedDescriptionKey: "Choice \(id) missing/disabled in \(label)"])
        }
        popup.select(item); try action(popup)
    }
    let original = window.frame
    var base = original
    var screen = CGRect(x: original.minX - 1000, y: original.minY - 1000, width: 2000, height: 2000)
    let savedTheme = model.theme, savedMode = model.mode, savedInterval = model.interval
    let savedSnapshot = model.snapshot, savedBucket = model.selectedBucketID
    let savedContext = model.localContextEnabled
    let savedAppearance = window.appearance
    var lifecycle = DrawerMonitorState()
    var installs = 0, removes = 0, hidden = 0
    var lockedShakes = 0, dragStarts = 0, dragEnds = 0
    model.onLockedDrag = { lockedShakes += 1 }
    model.onDragStart = { dragStarts += 1 }; model.onDragEnd = { dragEnds += 1 }
    let sync = {
        switch lifecycle.sync(expanded: model.drawer.isExpanded) {
        case .install: installs += 1
        case .remove: removes += 1
        case .none: break
        }
        let frame = DrawerGeometry.displayFrame(base: base, section: model.drawer.section, screen: screen)
        model.drawerPresentation = DrawerReveal.endpoint(section: model.drawer.section, base: base, screen: screen)
        window.setFrame(frame, display: true)
    }
    model.onDrawerChange = sync
    model.onDisplayPreferencesChange = { window.appearance = model.theme.appearance; sync() }
    model.onDismiss = { hidden += 1 }
    var memory = AttachmentMemory()
    let target = CGRect(x: original.minX - 700, y: original.minY - 150, width: 700, height: 500)
    let anchor = Attachment(edge: .right, offset: 90)
    let identity = AttachmentTargetID(processID: 7, launchDate: nil, windowID: 3)
    model.onDetach = {
        base = memory.detach(anchor: anchor, from: base, target: target, targetID: identity, screen: screen)
        model.isAttached = false; model.isLockedToWindow = false; sync()
    }
    model.onAttach = {
        let restored = memory.reattach(panel: base, target: target, targetID: identity, screen: screen)
        base = restored.frame(target: target, size: original.size, screen: screen)
        model.isAttached = true; model.isLockedToWindow = true; sync()
    }
    defer {
        model.closeDrawer()
        model.onDrawerChange = nil; model.onDisplayPreferencesChange = nil; model.onAttach = nil; model.onDetach = nil; model.onDismiss = nil
        model.onLockedDrag = nil; model.onDragStart = nil; model.onDragEnd = nil
        model.theme = savedTheme; model.mode = savedMode; model.interval = savedInterval
        model.snapshot = savedSnapshot; model.selectedBucketID = savedBucket; model.localContextEnabled = savedContext
        model.isAttached = true; model.canAttach = true; model.isLockedToWindow = true
        setLoginFixture(.notRegistered); model.loginMessage = nil; model.updateLoginStatus()
        window.appearance = savedAppearance; window.setFrame(original, display: false)
    }
    model.snapshot = try QuotaSnapshot.decode(Data(#"{"rateLimitsByLimitId":{"codex":{"limitName":"Codex","primary":{"usedPercent":26},"secondary":{"usedPercent":14}},"other":{"limitName":"另一额度","primary":{"usedPercent":44}}},"rateLimitResetCredits":{"availableCount":2}}"#.utf8))
    let originalHeads = try headRects()
    try click(find(ContextHitView.self)); try await settle()
    try require(model.settingsOpen && window.frame.height == original.height + DrawerGeometry.settingsHeight &&
                window.frame.minY == original.minY - DrawerGeometry.settingsHeight && window.frame.maxY == original.maxY,
                "Settings did not open downwards at the original header")
    try requireHeads(originalHeads, dy: [0,0,0])
    let session = views(host).compactMap { $0 as? QuotaHitView }.first { $0.row == .session }!
    try click(session); try await settle()
    try require(model.drawer.row == .session && installs == 1 && removes == 0 &&
                window.frame.minY == original.minY && window.frame.height == 188, "Settings → Session did not preserve upward direct switch")
    try requireHeads(originalHeads, dy: [72,0,0])
    try click(find(ContextHitView.self)); try await settle()
    try require(model.settingsOpen && installs == 1 && removes == 0, "Session → Settings stacked monitors")
    try requireHeads(originalHeads, dy: [0,0,0])
    let weekly = views(host).compactMap { $0 as? QuotaHitView }.first { $0.row == .weekly }!
    try click(weekly); try await settle()
    try require(model.drawer.row == .weekly && installs == 1 && window.frame.minY == original.minY &&
                window.frame.height == 188, "Settings → Weekly did not preserve upward direct switch")
    try requireHeads(originalHeads, dy: [72,72,0])
    try click(find(ContextHitView.self)); try await settle()
    try click(find(ContextHitView.self)); try await settle()
    try require(!model.drawer.isExpanded && window.frame == base, "Repeated Context did not close settings")
    try requireHeads(originalHeads, dy: [0,0,0])
    let context: ContextHitView = try find(ContextHitView.self)
    try require(context.accessibilityPerformPress(), "Context AX action unavailable")
    try await settle()
    // Open the native context menu above the collapsed height, consume its
    // original screen point, then execute the original Settings menu action.
    guard let panel = window as? QuotaPanel else { throw NSError(domain: "SettingsPreview", code: 6) }
    let presenter = PanelContextMenu()
    var captured: (NSMenu, CGPoint)?
    panel.onContextMenu = { point in presenter.show(model: model, at: point) { menu, point in captured = (menu, point) } }
    let hit = try find(ContextHitView.self)
    let pos = hit.convert(CGPoint(x: hit.bounds.midX, y: hit.bounds.midY), to: nil)
    let right = NSEvent.mouseEvent(with: .rightMouseDown, location: pos, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                 windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    let screenPoint = window.convertPoint(toScreen: pos)
    try require(pos.y > base.height && ResetDrawerMonitor.routeLocal(right, panel: panel, model: model) === right &&
                model.settingsOpen, "Local right click prematurely closed settings")
    panel.sendEvent(right)
    try require(captured?.1 == screenPoint && !model.drawer.isExpanded && window.frame == base, "Settings native menu lost original point")
    if let settingItem = captured?.0.items.first(where: { $0.title == "组件设置…" }), let action = settingItem.action {
        try require(NSApp.sendAction(action, to: settingItem.target, from: settingItem), "Original menu Settings action unavailable")
    } else { throw NSError(domain: "SettingsPreview", code: 7) }
    panel.onContextMenu = nil
    try await settle()
    try require(model.settingsOpen, "Context menu Settings did not open inline drawer")

    let theme: NSSegmentedControl = try find(NSSegmentedControl.self, label: "主题")
    theme.selectedSegment = 2; try action(theme); try await settle()
    try require(model.theme == .dark && defaults.string(forKey: "appearance") == "dark" && model.settingsOpen, "Theme did not persist or closed settings")
    let local: NSSwitch = try find(NSSwitch.self, label: "读取最近本地会话的上下文")
    local.state = .on; try action(local); try await settle()
    try require(model.localContextEnabled && defaults.bool(forKey: "localContextEnabled") && model.settingsOpen, "Local toggle failed")
    local.state = .off; try action(local)
    try select("额度类型", "other")
    try require(model.bucket?.id == "other", "Wrong bucket after native selection")
    let display: SettingsPopUpButton = try find(SettingsPopUpButton.self, label: "显示模式")
    let displayMenu = display.menu!
    let modeBeforeCancel = model.mode
    display.menuWillOpen(displayMenu)
    model.receiveDrawerInput(.lostFocus); model.receiveDrawerInput(.outsideClick)
    let esc = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                               isARepeat: false, keyCode: 53)!
    try require(ResetDrawerMonitor.routeLocal(esc, panel: window, model: model) === esc &&
                model.isTrackingSettingsMenu && model.settingsOpen, "Native menu lost local Esc or temporary focus")
    display.menuDidClose(displayMenu); try await settle()
    try require(model.mode == modeBeforeCancel && model.settingsOpen && !model.isTrackingSettingsMenu,
                "Native picker cancel changed state or left protection")
    display.menuWillOpen(displayMenu)
    try select("显示模式", "normal")
    display.menuDidClose(displayMenu); try await settle()
    try require(model.mode == .normal && defaults.string(forKey: "mode") == "normal" &&
                model.settingsOpen && !model.isTrackingSettingsMenu, "Native popup assignment or menu protection failed")
    try select("自动刷新", "120")
    try require(model.interval == 120 && defaults.double(forKey: "interval") == 120, "Refresh interval not persisted")
    // Use the product binding and anchor memory with an actual synthetic target.
    base = anchor.frame(target: target, size: original.size, screen: screen); sync()
    let atAnchor = base
    try select("窗口位置", "free"); try await settle()
    try require(!model.isAttached && model.settingsOpen, "Detach closed settings")
    try select("窗口位置", "attached"); try await settle()
    try require(model.isAttached && model.settingsOpen && base == atAnchor, "Reattach lost collapsed anchor")
    model.canAttach = false; model.isAttached = false; try await settle()
    let position: SettingsPopUpButton = try find(SettingsPopUpButton.self, label: "窗口位置")
    try require(position.itemArray.first(where: { ($0.representedObject as? String) == "attached" })?.isEnabled == false,
                "Unavailable attachment option was enabled")
    model.canAttach = true; model.isAttached = true
    let login: NSSwitch = try find(NSSwitch.self, label: "登录后自动启动")
    login.state = .on; try action(login); try await settle()
    try require(model.loginEnabled && model.settingsOpen, "Fixture login toggle failed")
    login.state = .off; try action(login)
    model.refreshing = true; try await settle()
    let refresh: NSButton = try find(NSButton.self, label: "立即刷新")
    try require(!refresh.isEnabled, "Refresh busy state enabled")
    model.refreshing = false; try await settle()
    try action(refresh)
    try require(model.settingsOpen, "Refresh closed settings")

    let pendingMenu: SettingsPopUpButton = try find(SettingsPopUpButton.self, label: "自动刷新")
    pendingMenu.menuWillOpen(pendingMenu.menu!)
    model.receiveDrawerInput(.externalClick)
    try require(model.settingsOpen, "External click interrupted tracking")
    pendingMenu.menuDidClose(pendingMenu.menu!)
    try await settle()
    try require(!model.drawer.isExpanded && window.frame == base && installs == removes && !model.isTrackingSettingsMenu,
                "Deferred external dismissal did not restore current base")

    // Partial and bottom-edge space, absolute head coordinates and drag
    // originating from the real collapsed frame even when presentation shifted.
    base = original; sync(); try await settle()
    func dragQuota(locked: Bool) throws {
        model.isLockedToWindow = locked
        let view = views(host).compactMap { $0 as? QuotaHitView }.first { $0.row == .session }!
        let start = window.convertPoint(toScreen: view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil))
        let end = CGPoint(x: start.x + 12, y: start.y + 8)
        func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: window.convertPoint(fromScreen: point), modifierFlags: [],
                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: event(.leftMouseDown, start))
        view.mouseDragged(with: event(.leftMouseDragged, end))
        view.mouseUp(with: event(.leftMouseUp, end))
        try require(!model.drawer.isExpanded && window.frame == (locked ? base : base.offsetBy(dx: 12, dy: 8)),
                    "Drag should first restore B, not use the settings presentation origin")
    }
    screen = CGRect(x: original.minX - 1000, y: original.minY - 250, width: 2000, height: 1000)
    try click(find(ContextHitView.self)); try await settle()
    try require(window.frame.height == 366 && window.frame.maxY == original.maxY, "Partial space should shorten rather than move header")
    try requireHeads(originalHeads, dy: [0,0,0])
    try dragQuota(locked: false); sync(); try await settle()
    try require(dragStarts == 1 && dragEnds == 1, "Partial free drag did not complete exactly once")

    screen = CGRect(x: original.minX - 1000, y: original.minY - 50, width: 2000, height: 325)
    try click(find(ContextHitView.self)); try await settle()
    try require(window.frame.height == 276 && window.frame.minY == screen.minY &&
                window.frame.maxY == original.maxY + 110 && screen.contains(window.frame), "Bottom edge did not minimally retreat")
    try requireHeads(originalHeads, dy: [110,110,110])
    try dragQuota(locked: true); try await settle()
    try require(lockedShakes == 1 && dragStarts == 1 && dragEnds == 1, "Locked edge drag did not shake exactly once")
    try click(find(ContextHitView.self)); try await settle()
    try dragQuota(locked: false); sync(); try await settle()
    try require(dragStarts == 2 && dragEnds == 2 && window.frame == base, "Bottom-edge free drag failed")
    model.isLockedToWindow = true

    // The minimum useful settings viewport still scrolls all the way to the
    // footer while the fixed Done button remains outside the scroller.
    try click(find(ContextHitView.self)); try await settle()
    try require(window.frame.height == 276 && screen.contains(window.frame), "Short screen clipped settings window")
    let scroll: NSScrollView = try find(NSScrollView.self)
    guard let document = scroll.documentView else { throw NSError(domain: "SettingsPreview", code: 5) }
    let done: NSButton = try find(NSButton.self, label: "完成")
    try require(!done.isDescendant(of: scroll) && document.bounds.height > scroll.documentVisibleRect.height,
                "Done is not fixed or settings do not scroll")
    let clip = scroll.contentView
    let bottom = document.isFlipped ? max(document.bounds.minY, document.bounds.maxY - clip.bounds.height) : document.bounds.minY
    clip.scroll(to: CGPoint(x: clip.bounds.minX, y: bottom)); scroll.reflectScrolledClipView(clip)
    try await settle()
    let exit: NSButton = try find(NSButton.self, label: "退出")
    let exitInDocument = exit.convert(exit.bounds, to: document)
    try require(scroll.documentVisibleRect.intersects(exitInDocument), "Cannot scroll to footer controls")
    try action(done); try await settle()
    try require(!model.drawer.isExpanded && window.frame == base, "Fixed Done failed to restore base")

    screen = CGRect(x: original.minX - 1000, y: original.minY - 1000, width: 2000, height: 2000)
    try click(find(ContextHitView.self)); try await settle()
    let counts = systemActionCounts()
    setLoginFixture(.requiresApproval); model.updateLoginStatus(); try await settle()
    try action(find(NSButton.self, label: "打开系统登录项")); try await settle()
    try require(systemActionCounts().0 == counts.0 + 1 && !model.drawer.isExpanded, "Fixture system login action not delivered")
    try click(find(ContextHitView.self)); try await settle()
    try action(find(NSButton.self, label: "收起到菜单栏")); try await settle()
    try require(hidden == 1 && !model.drawer.isExpanded, "Hide action did not close")
    try click(find(ContextHitView.self)); try await settle()
    try action(find(NSButton.self, label: "退出")); try await settle()
    try require(systemActionCounts().1 == counts.1 + 1 && !model.drawer.isExpanded, "Fixture quit not delivered")
    try require(installs == removes, "Drawer monitor lifecycle leaked")
    let reloaded = AppModel(defaults: defaults)
    try require(reloaded.theme == .dark && reloaded.mode == .normal && reloaded.interval == 120 &&
                !reloaded.drawer.isExpanded, "Old preference keys or closed-on-launch regression")
    print("PASS: downward settings (fixed heads/full/partial, minimal bottom retreat), upward Session/Weekly unchanged, drag from B and native controls/menu/scroll/footer/fixtures")
}
