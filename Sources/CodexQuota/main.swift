import AppKit
import SwiftUI
import ServiceManagement
import QuotaCore

signal(SIGPIPE, SIG_IGN)
let args = CommandLine.arguments

if args.contains("--check-quota") {
    guard let path = AppModel.codexExecutable() else { fputs("Codex executable not found\n", stderr); exit(1) }
    let client = QuotaClient(executableURL: path)
    var finished = false, success = false
    client.onSnapshot = { snapshot in
        for bucket in snapshot.buckets {
            print("\(bucket.id): primary remaining=\(bucket.primary.map { String($0.remainingPercent) } ?? "unknown")%, secondary remaining=\(bucket.secondary.map { String($0.remainingPercent) } ?? "unknown")%")
        }
        print("reset credits=\(snapshot.availableResetCredits.map(String.init) ?? "unknown")")
        success = true; finished = true
    }
    client.onStatus = { message, _ in if let message { fputs(message + "\n", stderr); finished = true } }
    client.refresh()
    let deadline = Date().addingTimeInterval(25)
    while !finished && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    client.stop(); exit(success ? 0 : 1)
}

if args.contains("--check-windows") {
    _ = NSApplication.shared
    let tracker = WindowTracker(); tracker.poll()
    print("Codex running=\(tracker.running), active=\(tracker.active), windows=\(tracker.windows.count)")
    for window in tracker.windows { print("id=\(window.id) visible=\(window.visible) frame=\(window.frame)") }
    exit(0)
}

if let index = args.firstIndex(of: "--render-previews"), args.count > index + 1 {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let directory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
    Task { @MainActor in
    do {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let suite = "io.github.MichaelZhanggd.CodexQuota.preview.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var fixtureLoginStatus: SMAppService.Status = .notRegistered
    var fixtureOpenedLogin = 0, fixtureQuit = 0
    let fixtureActions = SettingsSystemActions(loginStatus: { fixtureLoginStatus }, setLogin: { enabled in
        fixtureLoginStatus = enabled ? .enabled : .notRegistered
    }, openLoginSettings: { fixtureOpenedLogin += 1 }, quit: { fixtureQuit += 1 })
    let model = AppModel(defaults: defaults, settingsSystem: fixtureActions, localUsageReader: { nil })
    // Preview fixtures only. This path never runs during normal app startup.
    let now = Date().timeIntervalSince1970
    model.updatedAt = Date(); model.attachmentLabel = "已吸附"
    model.theme = .system
    guard AppModel(defaults: defaults).theme == .system, model.theme.appearance == nil else {
        fputs("Cannot restore system theme\n", stderr); exit(1)
    }
    for (name, theme, primaryUsed, secondaryUsed) in [
        ("sidebar-light", PanelTheme.light, 26, 14),
        ("sidebar-dark", .dark, 26, 14),
        ("sidebar-empty", .light, 0, 0),
        ("sidebar-warning", .light, 91, 100),
        ("sidebar-stale", .dark, 71, 81),
        ("sidebar-full", .dark, 0, 0),
        ("settings-light", .light, 26, 14),
        ("settings-dark", .dark, 26, 14),
        ("settings-short", .light, 26, 14),
        ("settings-long", .dark, 26, 14),
        ("drawer-session-light", .light, 26, 14),
        ("drawer-weekly-dark", .dark, 26, 14),
        ("drawer-session-dark", .dark, 26, 14),
        ("drawer-weekly-light", .light, 26, 14),
        ("drawer-waiting", .dark, 100, 14),
        ("drawer-unknown", .light, 26, 14),
        ("drawer-stale", .dark, 71, 81)
    ] {
        let settings = name.hasPrefix("settings-")
        let resetDetail = name.hasPrefix("drawer-")
        let reset = name == "drawer-waiting" ? now - 60 : now + 2880
        let weeklyReset = now + 568512
        model.snapshot = try QuotaSnapshot.decode(Data("{\"rateLimits\":{\"planType\":\"plus\",\"primary\":{\"usedPercent\":\(primaryUsed),\"windowDurationMins\":300,\"resetsAt\":\(reset)},\"secondary\":{\"usedPercent\":\(secondaryUsed),\"windowDurationMins\":10080,\"resetsAt\":\(weeklyReset)}},\"rateLimitResetCredits\":{\"availableCount\":2}}".utf8))
        if name == "sidebar-empty" || name == "drawer-unknown" { model.snapshot = nil }
        model.liveContext = name != "sidebar-empty" ? ContextUsage(used: 145000, capacity: 475000) : nil
        model.error = name == "sidebar-stale" || name == "drawer-stale" ? "预览：连接已中断" : nil
        model.loginMessage = nil
        fixtureLoginStatus = .notRegistered
        if name == "settings-long" {
            model.snapshot = try QuotaSnapshot.decode(Data(#"{"rateLimitsByLimitId":{"codex":{"limitName":"Codex","primary":{"usedPercent":26},"secondary":{"usedPercent":14}},"alternate":{"limitName":"其他额度类型","primary":{"usedPercent":44}}},"rateLimitResetCredits":{"availableCount":2}}"#.utf8))
            model.error = "合成状态：暂时无法连接额度服务。请在网络恢复后点击立即刷新，组件会自动重试。"
            fixtureLoginStatus = .requiresApproval
        }
        model.theme = theme
        guard AppModel(defaults: defaults).theme == theme else {
            fputs("Cannot restore selected theme\n", stderr); exit(1)
        }
        model.canAttach = true; model.isAttached = true; model.isLockedToWindow = true
        model.closeDrawer()
        if resetDetail { model.toggleDrawer(name.contains("weekly") ? .weekly : .session) }
        if settings { model.settingsOpen = true }
        let shortScreen = name == "settings-short"
        let previewScreen = CGRect(x: 0, y: 0, width: 1440, height: shortScreen ? 325 : 900)
        // Use a collapsed frame with actual space below it in the preview.
        let previewBase = CGRect(origin: CGPoint(x: 900, y: shortScreen ? 209 : 600), size: SidebarView.panelSize)
        model.drawerPresentation = DrawerReveal.endpoint(section: model.drawer.section, base: previewBase, screen: previewScreen)
        let host = NSHostingView(rootView: QuotaView(model: model))
        host.frame = CGRect(origin: .zero, size: CGSize(width: SidebarView.panelSize.width,
                         height: SidebarView.panelSize.height + model.drawerHeight))
        host.sizingOptions = []
        let window = QuotaPanel(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.appearance = model.theme.appearance
        window.contentView = host
        window.setFrameOrigin(CGPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        try await Task.sleep(nanoseconds: 300_000_000)
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        @MainActor func quotaTooltipCount(_ view: NSView) -> Int {
            (view.toolTip?.contains("剩余") == true ? 1 : 0)
                + view.subviews.reduce(0) { $0 + quotaTooltipCount($1) }
        }
        guard quotaTooltipCount(host) >= 2 else {
            fputs("Missing native quota tooltips\n", stderr); exit(1)
        }
        guard host.bounds.size == CGSize(width: SidebarView.panelSize.width,
              height: SidebarView.panelSize.height + model.drawerHeight) else {
            fputs("Unexpected sidebar size\n", stderr); exit(1)
        }
        if name == "sidebar-light" {
            try await checkSyntheticInputs(host: host, window: window, model: model)
            try await Task.sleep(nanoseconds: 250_000_000)
            host.layoutSubtreeIfNeeded()
            try await checkSettingsInputs(host: host, window: window, model: model, defaults: defaults,
                                          setLoginFixture: { fixtureLoginStatus = $0 },
                                          systemActionCounts: { (fixtureOpenedLogin, fixtureQuit) })
            try await Task.sleep(nanoseconds: 200_000_000)
            host.layoutSubtreeIfNeeded()
            try await checkMotionInputs(host: host, window: window, model: model, directory: directory,
                                        systemActionCounts: { (fixtureOpenedLogin, fixtureQuit) })
            try await Task.sleep(nanoseconds: 200_000_000)
            host.layoutSubtreeIfNeeded()
        }
        let actualTheme = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        guard actualTheme == (theme == .dark ? .darkAqua : .aqua) else {
            fputs("Selected theme did not reach the window\n", stderr); exit(1)
        }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(1) }
        host.cacheDisplay(in: host.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("\(name).png"))
        window.orderOut(nil)
        print(directory.appendingPathComponent("\(name).png").path)
    }
    exit(0)
    } catch { fputs("Preview rendering failed: \(error)\n", stderr); exit(1) }
    }
    app.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
