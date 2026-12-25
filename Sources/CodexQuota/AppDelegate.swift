import AppKit
import Carbon
import SwiftUI
import QuotaCore

final class QuotaPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var onContextMenu: ((CGPoint) -> Void)?

    @discardableResult
    func presentContextMenu(at windowPoint: CGPoint) -> Bool {
        guard let onContextMenu else { return false }
        // The callback may shrink the panel immediately. Translate the mouse
        // position into screen coordinates first, then consume this event.
        let screenPoint = convertPoint(toScreen: windowPoint)
        onContextMenu(screenPoint)
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        let contextual = event.type == .rightMouseDown ||
            (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        if contextual, event.window === self, presentContextMenu(at: event.locationInWindow) { return }
        super.sendEvent(event)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    let tracker = WindowTracker()
    private var panel: QuotaPanel!
    private let drawerMonitor = ResetDrawerMonitor()
    private let contextMenu = PanelContextMenu()
    private var drawerAnimator: DrawerAnimator?
    private var drawerOriginPID: pid_t?
    // Only the collapsed logical frame participates in anchoring and persistence.
    private var logicalFrame = CGRect(origin: .zero, size: SidebarView.panelSize)
    private var flashEnd: DispatchWorkItem?
    private var statusItem: NSStatusItem!
    private var attachment: Attachment?
    private var attachmentMemory = AttachmentMemory()
    private var wantsAttachment = true
    private var dragOrigin: CGPoint?
    private var dismissed = false
    private var peekUntil = Date.distantPast
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        signal(SIGPIPE, SIG_IGN)
        if NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.MichaelZhanggd.CodexQuota").count > 1 {
            NSApp.terminate(nil); return
        }
        loadAttachment()
        panel = QuotaPanel(contentRect: CGRect(origin: .zero, size: SidebarView.panelSize),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Codex Quota"
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.delegate = self
        panel.onContextMenu = { [weak self] point in
            guard let self else { return }
            self.contextMenu.show(model: self.model, at: point)
        }
        let host = NSHostingView(rootView: QuotaView(model: model))
        host.sizingOptions = [] // NSPanel owns the fixed size.
        panel.contentView = host
        drawerAnimator = DrawerAnimator(panel: panel, model: model)
        restoreFrame()
        model.onDisplayPreferencesChange = { [weak self] in self?.applyDisplayPreferences() }
        model.onData = { [weak self] in self?.updateStatusItem() }
        model.onDrawerChange = { [weak self] in self?.syncDrawer() }
        model.onDrawerImmediate = { [weak self] in self?.renderFrame(immediate: true) }
        model.onLockedDrag = { [weak self] in self?.indicateLocked() }
        model.onAttach = { [weak self] in self?.attachToCurrent() }
        model.onDetach = { [weak self] in self?.detach() }
        model.onDismiss = { [weak self] in self?.model.closeDrawer(immediate: true); self?.dismissed = true; self?.panel.orderOut(nil) }
        model.onDragStart = { [weak self] in
            guard let self else { return }
            self.model.closeDrawer(immediate: true)
            self.dragOrigin = self.logicalFrame.origin
        }
        model.onDragEnd = { [weak self] in self?.endDrag() }
        createStatusItem()
        tracker.onUpdate = { [weak self] in self?.updatePanel() }
        tracker.start()
        model.start()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.willSleepNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let self else { return }
                if name == NSWorkspace.didActivateApplicationNotification,
                   let activated = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                    // A native menu may temporarily activate this process and
                    // return to the original app. Neither is a true app switch.
                    if activated.processIdentifier != ProcessInfo.processInfo.processIdentifier &&
                        activated.processIdentifier != self.drawerOriginPID {
                        self.model.receiveDrawerInput(.appChanged)
                    }
                } else if name == NSWorkspace.activeSpaceDidChangeNotification ||
                    name == NSWorkspace.willSleepNotification || name == NSWorkspace.didWakeNotification {
                    self.model.closeDrawer(immediate: true)
                }
                self.tracker.poll()
            })
        }
        observers.append(center.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { self?.renderFrame(immediate: true) }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.logicalFrame = Attachment.fit(self.logicalFrame, in: WindowTracker.screen(for: self.logicalFrame))
            self.tracker.poll()
            self.updatePanel()
        })
        applyDisplayPreferences()
        // Launch is an explicit request to see the app; login startup remains unobtrusive.
        let loginLaunch = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if !CommandLine.arguments.contains("--background") && !loginLaunch { reveal() }
    }

    private func loadAttachment() {
        let defaults = UserDefaults.standard
        attachment = nil
        wantsAttachment = defaults.object(forKey: "sidebar.wantsAttachment") == nil || defaults.bool(forKey: "sidebar.wantsAttachment")
        if let data = defaults.data(forKey: "sidebar.attachment") { attachment = try? JSONDecoder().decode(Attachment.self, from: data) }
        if wantsAttachment && attachment == nil { attachment = .centeredRight }
        attachmentMemory = AttachmentMemory()
        if !wantsAttachment, let data = defaults.data(forKey: "sidebar.attachmentMemory"),
           let saved = try? JSONDecoder().decode(AttachmentMemory.self, from: data) { attachmentMemory = saved }
        if !wantsAttachment { attachment = nil }
        model.isAttached = wantsAttachment && attachment != nil
    }

    private func saveAttachment() {
        UserDefaults.standard.set(wantsAttachment, forKey: "sidebar.wantsAttachment")
        UserDefaults.standard.set(attachment.flatMap { try? JSONEncoder().encode($0) }, forKey: "sidebar.attachment")
        UserDefaults.standard.set(try? JSONEncoder().encode(attachmentMemory), forKey: "sidebar.attachmentMemory")
    }

    private func restoreFrame() {
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let size = SidebarView.panelSize
        var frame = CGRect(x: screen.maxX - size.width - 24, y: (screen.midY - size.height / 2).rounded(),
                           width: size.width, height: size.height)
        if let saved = UserDefaults.standard.string(forKey: "sidebar.panelFrame") {
            let old = NSRectFromString(saved)
            if old.width > 0, old.origin.x.isFinite, old.origin.y.isFinite {
                frame.origin = CGPoint(x: old.minX, y: old.maxY - frame.height)
            }
        }
        logicalFrame = Attachment.fit(frame, in: WindowTracker.screen(for: frame))
        panel.setFrame(logicalFrame, display: false)
    }

    private func applyDisplayPreferences() {
        panel.appearance = model.theme.appearance
        panel.level = model.mode == .normal ? .normal : .floating
        updatePanel(); updateStatusItem()
    }

    private func syncDrawer() {
        guard panel != nil else { return }
        let expanded = model.drawer.isExpanded
        if expanded {
            if drawerOriginPID == nil { drawerOriginPID = NSWorkspace.shared.frontmostApplication?.processIdentifier }
        } else { drawerOriginPID = nil }
        drawerMonitor.sync(expanded: expanded, panel: panel, model: model)
        renderFrame()
    }

    private func renderFrame(immediate: Bool = false) {
        guard dragOrigin == nil else { return }
        let screen = WindowTracker.screen(for: logicalFrame)
        let targetHeight = DrawerGeometry.addedHeight(base: logicalFrame, section: model.drawer.section, screen: screen)
        // A physically impossible viewport must not claim settings are open.
        if model.settingsOpen && targetHeight <= 0 { model.closeDrawer(immediate: true); return }
        drawerAnimator?.update(base: logicalFrame, screen: screen, immediate: immediate)
    }

    private func updatePanel() {
        guard panel != nil, dragOrigin == nil else { return }
        let target = tracker.selected
        let available = tracker.windows.contains(where: \.visible)
        if model.canAttach != available { model.canAttach = available }
        let locked = wantsAttachment && target?.visible == true
        if model.isLockedToWindow != locked { model.isLockedToWindow = locked }
        if wantsAttachment, let attachment, let target, target.visible {
            logicalFrame = attachment.frame(target: target.frame, size: SidebarView.panelSize, screen: WindowTracker.screen(for: target.frame))
        }
        let label: String
        if !tracker.running { label = "Codex 未运行" }
        else if target == nil { label = wantsAttachment ? "等待所选 Codex 窗口；可切换到自由移动" : "请选择 Codex 窗口" }
        else if !wantsAttachment { label = "自由位置" }
        else { label = target?.visible == true ? "已吸附" : "窗口已收起" }
        if model.attachmentLabel != label { model.attachmentLabel = label }
        let interacting = model.settingsOpen
        let show = !dismissed && (model.mode.shouldShow(targetVisible: target?.visible == true, targetActive: tracker.active) || Date() < peekUntil || interacting)
        if show {
            renderFrame()
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else {
            model.closeDrawer(immediate: true)
            if panel.isVisible { panel.orderOut(nil) }
        }
    }

    private func endDrag() {
        // A simple click must not replace the centered dock with a fixed offset.
        guard let origin = dragOrigin else { return }
        // onDragStart occurs only once the user crosses the drag threshold.
        attachmentMemory.userMoved()
        // The drawer closed synchronously at drag start. The real frame is now
        // exactly the 116pt base being moved by the user.
        let dragged = CGRect(origin: panel.frame.origin, size: SidebarView.panelSize)
        guard dragged.origin != origin else { dragOrigin = nil; saveAttachment(); updatePanel(); return }
        dismissed = false
        tracker.poll()
        let match = tracker.windows.filter(\.visible).compactMap { window -> (CodexWindow, Attachment, CGFloat)? in
            guard let attachment = Attachment.snap(panel: dragged, target: window.frame, screen: WindowTracker.screen(for: window.frame)) else { return nil }
            let snapped = attachment.frame(target: window.frame, size: SidebarView.panelSize, screen: WindowTracker.screen(for: window.frame))
            return (window, attachment, hypot(snapped.minX - dragged.minX, snapped.minY - dragged.minY))
        }.min { $0.2 < $1.2 }
        if let match {
            attachment = match.1; wantsAttachment = true; tracker.select(match.0)
        } else { attachment = nil; wantsAttachment = false }
        model.isAttached = wantsAttachment
        dragOrigin = nil
        saveAttachment()
        logicalFrame = Attachment.fit(dragged, in: WindowTracker.screen(for: dragged))
        UserDefaults.standard.set(NSStringFromRect(logicalFrame), forKey: "sidebar.panelFrame")
        updatePanel()
    }

    private func attachToCurrent() {
        guard !model.isLockedToWindow else { return }
        if !model.settingsOpen { model.closeDrawer(immediate: true) }
        let currentFrame = logicalFrame
        tracker.poll()
        guard let target = tracker.windows.first(where: \.visible) else { return }
        attachment = attachmentMemory.reattach(panel: currentFrame, target: target.frame, targetID: target.identity,
                                                screen: WindowTracker.screen(for: target.frame))
        wantsAttachment = true
        model.isAttached = true
        tracker.select(target); saveAttachment(); updatePanel()
    }

    private func detach() {
        guard wantsAttachment else { return }
        if !model.settingsOpen { model.closeDrawer(immediate: true) }
        attachmentMemory.userMoved()
        if let attachment, let target = tracker.selected {
            let screen = WindowTracker.screen(for: target.frame)
            let freeFrame = attachmentMemory.detach(anchor: attachment, from: logicalFrame, target: target.frame,
                                                    targetID: target.identity, screen: screen)
            logicalFrame = freeFrame
        }
        attachment = nil
        wantsAttachment = false; model.isAttached = false
        UserDefaults.standard.set(NSStringFromRect(logicalFrame), forKey: "sidebar.panelFrame")
        saveAttachment(); updatePanel()
    }

    private func indicateLocked() {
        guard let content = panel.contentView else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            flashEnd?.cancel()
            model.lockFlash = true
            let reset = DispatchWorkItem { [weak self] in self?.model.lockFlash = false }
            flashEnd = reset
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: reset)
        } else {
            // Presentation-layer only: no real window movement, preference write or anchor change.
            content.wantsLayer = true
            let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
            shake.values = [0, -3.5, 3.5, -2, 1, 0]
            shake.duration = 0.23
            content.layer?.add(shake, forKey: "lockedDrag")
        }
    }

    private func createStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusClick(_:))
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusItem()
    }

    private func updateStatusItem() {
        guard statusItem != nil else { return }
        let value = model.bucket?.primary?.remainingPercent
        statusItem.button?.image = NSImage(systemSymbolName: "terminal", accessibilityDescription: "Codex 额度")
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        statusItem.button?.title = " \(value.map { "\($0)%" } ?? "—")\(model.isStale() ? " ·" : "")"
        statusItem.button?.toolTip = "Codex 剩余额度 · 点击显示 · 右键打开菜单"
    }

    @objc private func statusClick(_ sender: NSStatusBarButton) {
        model.closeDrawer(immediate: true)
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            for mode in DisplayMode.allCases {
                let item = NSMenuItem(title: mode.title, action: #selector(selectMode(_:)), keyEquivalent: "")
                item.target = self; item.representedObject = mode.rawValue; item.state = model.mode == mode ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
            let items: [(String, Selector)] = [("显示额度", #selector(reveal)), ("组件设置…", #selector(showSettings)),
                ("立即刷新", #selector(refresh)), ("退出 Codex Quota", #selector(quit))]
            for (title, action) in items { let item = NSMenuItem(title: title, action: action, keyEquivalent: ""); item.target = self; menu.addItem(item) }
            statusItem.menu = menu; sender.performClick(nil); statusItem.menu = nil
        } else { reveal() }
    }

    @objc private func showSettings() {
        reveal()
        model.settingsOpen = true
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = DisplayMode(rawValue: raw) { model.mode = mode; reveal() }
    }
    @objc private func refresh() { model.refresh() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc func reveal() {
        dismissed = false; peekUntil = Date().addingTimeInterval(12)
        updatePanel(); panel.orderFrontRegardless()
    }

    func windowDidResignKey(_ notification: Notification) {
        model.receiveDrawerInput(.lostFocus)
        updatePanel()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reveal(); return true
    }
    func applicationWillTerminate(_ notification: Notification) {
        model.closeDrawer(immediate: true)
        UserDefaults.standard.set(NSStringFromRect(logicalFrame), forKey: "sidebar.panelFrame")
        flashEnd?.cancel()
        model.stop(); tracker.stop()
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
