import AppKit
import SwiftUI
import ServiceManagement
import QuotaCore

enum PanelTheme: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

final class AppModel: ObservableObject {
    @Published var snapshot: QuotaSnapshot?
    @Published var updatedAt: Date?
    @Published var error: String?
    @Published var refreshing = false
    @Published var attachmentLabel = "等待 Codex 窗口"
    @Published var isAttached = false
    @Published var liveContext: ContextUsage?
    @Published private var localContext: ContextUsage?
    @Published var localContextEnabled: Bool {
        didSet {
            defaults.set(localContextEnabled, forKey: "localContextEnabled")
            updateLocalContext()
        }
    }
    var contextUsage: ContextUsage? { liveContext ?? localContext }
    private var contextRequest = 0
    @Published var mode: DisplayMode { didSet { defaults.set(mode.rawValue, forKey: "mode"); onDisplayPreferencesChange?() } }
    @Published var interval: Double { didSet { defaults.set(interval, forKey: "interval"); scheduleRefresh() } }
    @Published var theme: PanelTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: "appearance")
            onDisplayPreferencesChange?()
        }
    }
    @Published var selectedBucketID = "codex" { didSet { onData?() } }
    @Published var loginEnabled = false
    @Published var loginMessage: String?
    @Published var settingsOpen = false {
        didSet { if settingsOpen { closeDrawer() } }
    }
    @Published private(set) var drawer = ResetDrawerState()
    var onDrawerChange: (() -> Void)?

    func toggleDrawer(_ row: ResetRow) {
        guard !settingsOpen else { return }
        drawer.toggle(row)
        onDrawerChange?()
    }

    func closeDrawer() {
        guard drawer.row != nil else { return }
        drawer.close()
        onDrawerChange?()
    }

    func receiveDrawerInput(_ input: DrawerInput) {
        if input.shouldClose { closeDrawer() }
    }
    var onLockedDrag: (() -> Void)?
    @Published var lockFlash = false
    @Published var canAttach = false
    @Published var isLockedToWindow = false
    var onDisplayPreferencesChange: (() -> Void)?
    var onData: (() -> Void)?
    var onAttach: (() -> Void)?
    var onDetach: (() -> Void)?
    var onDragStart: (() -> Void)?
    var onDragEnd: (() -> Void)?
    var onDismiss: (() -> Void)?
    private let defaults: UserDefaults
    private var client: QuotaClient?
    private var refreshTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        localContextEnabled = defaults.bool(forKey: "localContextEnabled")
        mode = DisplayMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .always
        let saved = defaults.double(forKey: "interval")
        interval = [30, 60, 120, 300].contains(saved) ? saved : 60
        theme = defaults.string(forKey: "appearance").flatMap(PanelTheme.init(rawValue:)) ?? .system
    }

    var bucket: QuotaBucket? {
        snapshot?.buckets.first(where: { $0.id == selectedBucketID }) ?? snapshot?.buckets.first
    }
    func toggleAttachment() {
        switch AttachmentToggleAction.next(isAttached: isAttached) {
        case .attach: onAttach?()
        case .detach: onDetach?()
        }
    }
    func isStale(at now: Date = Date()) -> Bool {
        guard let updatedAt = bucket.flatMap({ snapshot?.receivedAt[$0.id] }) ?? updatedAt else { return true }
        return error != nil || now.timeIntervalSince(updatedAt) > max(90, interval * 2)
    }

    func start() {
        guard let executable = Self.codexExecutable() else {
            error = "未找到 Codex，请先安装并登录 Codex 桌面应用。"; return
        }
        let client = QuotaClient(executableURL: executable)
        self.client = client
        client.onContextUsage = { [weak self] usage in
            guard let self else { return }
            self.liveContext = usage
            if usage != nil {
                self.contextRequest += 1
                self.localContext = nil
            }
        }
        client.onSnapshot = { [weak self] snapshot in
            guard let self else { return }
            self.snapshot = snapshot; self.updatedAt = Date(); self.error = nil; self.refreshing = false
            self.onData?()
        }
        client.onStatus = { [weak self] error, busy in
            guard let self else { return }
            self.refreshing = busy
            if let error { self.error = error }
            self.onData?()
        }
        refresh(); scheduleRefresh(); updateLoginStatus()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshTimer?.invalidate(); self?.client?.stop()
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh(); self?.scheduleRefresh()
        })
    }

    func stop() {
        contextRequest += 1
        refreshTimer?.invalidate(); client?.stop()
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        workspaceObservers = []
    }

    func refresh() {
        client?.refresh()
        updateLocalContext()
    }

    private func updateLocalContext() {
        contextRequest += 1
        let request = contextRequest
        guard localContextEnabled, liveContext == nil else { localContext = nil; return }
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap {
            $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil
        }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let sessions = home.appendingPathComponent("sessions", isDirectory: true)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let usage = ContextUsage.latest(in: sessions)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.contextRequest == request else { return }
                self.localContext = usage
            }
        }
    }

    private func scheduleRefresh() {
        refreshTimer?.invalidate()
        guard client != nil else { return }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func updateLoginStatus() {
        loginEnabled = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval { loginMessage = "请在系统登录项中允许 Codex Quota。" }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginMessage = nil
            updateLoginStatus()
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            loginMessage = "设置未生效，请在系统设置 → 通用 → 登录项中管理。"
            updateLoginStatus()
        }
    }

    static func codexExecutable() -> URL? {
        let bundle = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")
        let bundles = [bundle, URL(fileURLWithPath: "/Applications/ChatGPT.app"),
                       URL(fileURLWithPath: "/Applications/Codex.app")].compactMap { $0 }
        let candidates = bundles.flatMap { bundle in
            ["Contents/Resources/codex-cli/bin/codex", "Contents/Resources/codex"].map {
                bundle.appendingPathComponent($0)
            }
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
