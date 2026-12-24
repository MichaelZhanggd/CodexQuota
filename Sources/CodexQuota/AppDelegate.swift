import AppKit
import Carbon
import SwiftUI
import QuotaCore

final class QuotaPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    let tracker = WindowTracker()
    private var panel: QuotaPanel!
    private let detail = ResetDetailPresenter()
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
        let host = NSHostingView(rootView: QuotaView(model: model))
        host.sizingOptions = [] // NSPanel owns the fixed size.
        panel.contentView = host
        restoreFrame()
        model.onDisplayPreferencesChange = { [weak self] in self?.applyDisplayPreferences() }
        model.onData = { [weak self] in self?.updateStatusItem() }
        model.onDetail = { [weak self] row, anchor in
            guard let self else { return }
            self.detail.toggle(row, from: anchor, model: self.model)
        }
        model.onCloseDetail = { [weak self] in self?.detail.close() }
        model.onLockedDrag = { [weak self] in self?.indicateLocked() }
        model.onAttach = { [weak self] in self?.attachToCurrent() }
        model.onDetach = { [weak self] in self?.detach() }
        model.onDismiss = { [weak self] in self?.detail.close(); self?.dismissed = true; self?.panel.orderOut(nil) }
        model.onDragStart = { [weak self] in
            guard let self else { return }
            self.dragOrigin = self.panel.frame.origin
        }
        model.onDragEnd = { [weak self] in self?.endDrag() }
        createStatusItem()
        tracker.onUpdate = { [weak self] in self?.updatePanel() }
        tracker.start()
        model.start()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.tracker.poll() })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.panel.setFrame(Attachment.fit(self.panel.frame, in: WindowTracker.screen(for: self.panel.frame)), display: true)
            self.tracker.poll()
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
        panel.setFrame(Attachment.fit(frame, in: WindowTracker.screen(for: frame)), display: false)
    }

    private func applyDisplayPreferences() {
        panel.appearance = model.theme.appearance
        panel.level = model.mode == .normal ? .normal : .floating
        updatePanel(); updateStatusItem()
    }

    private func updatePanel() {
        guard panel != nil, dragOrigin == nil else { return }
        let target = tracker.selected
        let available = tracker.windows.contains(where: \.visible)
        if model.canAttach != available { model.canAttach = available }
        let locked = wantsAttachment && target?.visible == true
        if model.isLockedToWindow != locked { model.isLockedToWindow = locked }
        if wantsAttachment, let attachment, let target, target.visible {
            let frame = attachment.frame(target: target.frame, size: SidebarView.panelSize, screen: WindowTracker.screen(for: target.frame))
            if frame != panel.frame { panel.setFrame(frame, display: true) }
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
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if panel.isVisible { detail.close(); panel.orderOut(nil) }
    }

    private func endDrag() {
        // A simple click must not replace the centered dock with a fixed offset.
        guard let origin = dragOrigin else { return }
        // onDragStart occurs only once the user crosses the drag threshold.
        attachmentMemory.userMoved()
        guard panel.frame.origin != origin else { dragOrigin = nil; saveAttachment(); updatePanel(); return }
        dismissed = false
        tracker.poll()
        let match = tracker.windows.filter(\.visible).compactMap { window -> (CodexWindow, Attachment, CGFloat)? in
            guard let attachment = Attachment.snap(panel: panel.frame, target: window.frame, screen: WindowTracker.screen(for: window.frame)) else { return nil }
            let snapped = attachment.frame(target: window.frame, size: SidebarView.panelSize, screen: WindowTracker.screen(for: window.frame))
            return (window, attachment, hypot(snapped.minX - panel.frame.minX, snapped.minY - panel.frame.minY))
        }.min { $0.2 < $1.2 }
        if let match {
            attachment = match.1; wantsAttachment = true; tracker.select(match.0)
        } else { attachment = nil; wantsAttachment = false }
        model.isAttached = wantsAttachment
        dragOrigin = nil
        saveAttachment()
        panel.setFrame(Attachment.fit(panel.frame, in: WindowTracker.screen(for: panel.frame)), display: true)
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "sidebar.panelFrame")
        updatePanel()
    }

    private func attachToCurrent() {
        guard !model.isLockedToWindow else { return }
        let currentFrame = panel.frame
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
        attachmentMemory.userMoved()
        if let attachment, let target = tracker.selected {
            let screen = WindowTracker.screen(for: target.frame)
            let freeFrame = attachmentMemory.detach(anchor: attachment, from: panel.frame, target: target.frame,
                                                    targetID: target.identity, screen: screen)
            panel.setFrame(freeFrame, display: true)
        }
        attachment = nil
        wantsAttachment = false; model.isAttached = false
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "sidebar.panelFrame")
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

    func windowDidResignKey(_ notification: Notification) { updatePanel() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reveal(); return true
    }
    func applicationWillTerminate(_ notification: Notification) {
        if let panel { UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "sidebar.panelFrame") }
        detail.close(); flashEnd?.cancel()
        model.stop(); tracker.stop()
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
