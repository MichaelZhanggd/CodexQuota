import AppKit
import SwiftUI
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
    let model = AppModel(defaults: defaults)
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
        model.theme = theme
        guard AppModel(defaults: defaults).theme == theme else {
            fputs("Cannot restore selected theme\n", stderr); exit(1)
        }
        model.canAttach = true; model.isAttached = true; model.isLockedToWindow = true
        model.closeDrawer()
        if resetDetail { model.toggleDrawer(name.contains("weekly") ? .weekly : .session) }
        let host = NSHostingView(rootView: Group {
            if settings { QuotaSettingsView(model: model).background(Color(nsColor: .windowBackgroundColor)) }
            else { QuotaView(model: model) }
        })
        host.frame = CGRect(origin: .zero, size: settings ? host.fittingSize : CGSize(width: SidebarView.panelSize.width,
                         height: SidebarView.panelSize.height + (resetDetail ? DrawerGeometry.height : 0)))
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
        guard settings || quotaTooltipCount(host) >= 2 else {
            fputs("Missing native quota tooltips\n", stderr); exit(1)
        }
        guard settings || host.bounds.size == CGSize(width: SidebarView.panelSize.width,
              height: SidebarView.panelSize.height + (resetDetail ? DrawerGeometry.height : 0)) else {
            fputs("Unexpected sidebar size\n", stderr); exit(1)
        }
        if name == "sidebar-light" {
            try await checkSyntheticInputs(host: host, window: window, model: model)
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
