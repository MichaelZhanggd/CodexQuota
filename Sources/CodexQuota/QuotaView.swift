import AppKit
import SwiftUI
import QuotaCore

struct QuotaView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        SidebarView(model: model)
            .preferredColorScheme(model.theme.colorScheme)
    }
}

struct QuotaSettingsView: View {
    @ObservedObject var model: AppModel
    let ink: Color
    let warning: Color
    let fullHeight: CGFloat
    @Environment(\.colorScheme) private var scheme
    private var gate: SettingsInputGate { SettingsInputGate(model) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3").foregroundStyle(ink.opacity(0.72)).accessibilityHidden(true)
                Text("组件设置").font(.system(size: 13, weight: .semibold))
                Spacer()
                if fullHeight < DrawerGeometry.settingsHeight || (model.snapshot?.buckets.count ?? 0) > 1 ||
                    model.loginMessage != nil || model.error != nil {
                    Label("可滚动", systemImage: "arrow.up.arrow.down")
                        .font(.system(size: 9)).foregroundStyle(ink.opacity(0.72))
                }
                SettingsActionButton(gate: gate, title: "完成", quiet: true) { model.closeDrawer() }
                    .id(model.settingsGeneration)
                    .frame(width: 45, height: 21)
            }
            .padding(.horizontal, 11)
            .frame(height: 34)
            line
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("主题").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.opacity(0.72))
                    SettingsThemeControl(gate: gate, selection: model.theme) { model.theme = $0 }
                        .id(model.settingsGeneration)
                        .frame(height: 23)
                    line
                    switchRow("读取最近本地会话的上下文", isOn: model.localContextEnabled) { model.localContextEnabled = $0 }
                    help("仅在缺少实时读数时补充。在本机读取最近会话日志末尾的用量，不保存或上传；可能与前台会话不同。")
                    if (model.snapshot?.buckets.count ?? 0) > 1 {
                        pickerRow("额度类型", choices: (model.snapshot?.buckets ?? []).map {
                            .init(id: $0.id, title: $0.limitName ?? $0.id)
                        }, selected: model.bucket?.id ?? model.selectedBucketID) { model.selectedBucketID = $0 }
                    }
                    pickerRow("显示模式", choices: DisplayMode.allCases.map { .init(id: $0.rawValue, title: $0.title) },
                              selected: model.mode.rawValue) { if let mode = DisplayMode(rawValue: $0) { model.mode = mode } }
                    help(model.mode == .follow ? "跟随 Codex 移动与显隐；切换到其他应用时收起。" :
                        (model.mode == .always ? "Codex 最小化或隐藏后，组件仍置顶显示。" : "作为普通窗口显示，不覆盖其他应用。"))
                    pickerRow("窗口位置", choices: [.init(id: "attached", title: "吸附当前 Codex", enabled: model.canAttach),
                                                    .init(id: "free", title: "自由移动")],
                              selected: model.isAttached ? "attached" : "free") { choice in
                        let requested = choice == "attached"
                        guard requested != model.isAttached, !requested || model.canAttach else { return }
                        if requested { model.onAttach?() } else { model.onDetach?() }
                    }
                    help(model.attachmentLabel)
                    line
                    HStack {
                        Text(model.snapshot?.availableResetCredits.map { "重置卡 \($0) 张" } ?? "重置卡 —")
                        Spacer()
                        SettingsActionButton(gate: gate, title: "立即刷新", enabled: !model.refreshing) { model.refresh() }
                            .id(model.settingsGeneration)
                            .frame(width: 71, height: 22)
                    }
                    pickerRow("自动刷新", choices: [.init(id: "30", title: "30 秒"), .init(id: "60", title: "1 分钟"),
                                                    .init(id: "120", title: "2 分钟"), .init(id: "300", title: "5 分钟")],
                              selected: String(Int(model.interval))) { if let n = Double($0) { model.interval = n } }
                    switchRow("登录后自动启动", isOn: model.loginEnabled) { model.setLogin($0) }
                    if let message = model.loginMessage {
                        help(message, tint: warning)
                        SettingsActionButton(gate: gate, title: "打开系统登录项") { model.openLoginSettings() }
                            .id(model.settingsGeneration)
                            .frame(width: 113, height: 22)
                    }
                    if let error = model.error { help(error, tint: warning) }
                    line
                    HStack {
                        SettingsActionButton(gate: gate, title: "收起到菜单栏", quiet: true) {
                            model.closeDrawer(); model.onDismiss?()
                        }.id(model.settingsGeneration).frame(width: 99, height: 23, alignment: .leading)
                        Spacer()
                        SettingsActionButton(gate: gate, title: "退出", quiet: true) { model.quitFromSettings() }
                            .id(model.settingsGeneration)
                            .frame(width: 45, height: 23)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(ink)
        .font(.system(size: 12))
        .lineLimit(nil)
        .background(ink.opacity(scheme == .dark ? 0.06 : 0.035), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(ink.opacity(scheme == .dark ? 0.12 : 0.10))
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 9)
        .frame(height: fullHeight)
        .onAppear { model.updateLoginStatus() }
    }

    private var line: some View { Rectangle().fill(ink.opacity(0.11)).frame(height: 1) }

    private func help(_ text: String, tint: Color? = nil) -> some View {
        Text(text).font(.system(size: 10)).foregroundStyle(tint ?? ink.opacity(0.70))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pickerRow(_ title: String, choices: [SettingsChoice], selected: String,
                           choose: @escaping (String) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title).fixedSize()
            Spacer(minLength: 3)
            SettingsPicker(model: model, gate: gate, label: title, choices: choices, selected: selected, choose: choose)
                .id(model.settingsGeneration)
                .frame(width: 143, height: 22)
        }
    }

    private func switchRow(_ title: String, isOn: Bool, change: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            SettingsSwitch(gate: gate, label: title, isOn: isOn, change: change)
                .id(model.settingsGeneration).frame(width: 32, height: 20)
        }
    }
}
