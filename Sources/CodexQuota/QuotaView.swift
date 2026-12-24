import AppKit
import SwiftUI
import ServiceManagement
import QuotaCore

struct QuotaView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SidebarView(model: model)
            .popover(isPresented: $model.settingsOpen, arrowEdge: .leading) { QuotaSettingsView(model: model) }
            .contextMenu {
                Button("组件设置…") { model.settingsOpen = true }
                Button("立即刷新") { model.refresh() }
                Button(model.isAttached ? "解除吸附" : "吸附当前 Codex") { model.toggleAttachment() }
                    .disabled(!model.isAttached && !model.canAttach)
                Divider()
                modeMenu
                Divider()
                Button("收起到菜单栏") { model.onDismiss?() }
            }
            .preferredColorScheme(model.theme.colorScheme)
    }

    @ViewBuilder private var modeMenu: some View {
        ForEach(DisplayMode.allCases, id: \.rawValue) { mode in
            Button { model.mode = mode } label: { Label(mode.title, systemImage: model.mode == mode ? "checkmark" : mode.symbol) }
        }
    }

}

struct QuotaSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("组件设置").font(.system(size: 14, weight: .semibold)); Spacer(); Button("完成") { model.settingsOpen = false }.buttonStyle(.plain) }
            VStack(alignment: .leading, spacing: 6) {
                Text("主题").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Picker("主题", selection: $model.theme) {
                    ForEach(PanelTheme.allCases, id: \.self) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }
            Divider()
            Toggle("读取最近本地会话的上下文", isOn: $model.localContextEnabled)
                .toggleStyle(.switch).controlSize(.small)
            Text("仅在缺少实时读数时用作补充。开启后，在本机检查最近更新的会话日志末尾，提取用量，不保存或上传。可能与前台会话不同。")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if (model.snapshot?.buckets.count ?? 0) > 1 {
                Picker("额度类型", selection: $model.selectedBucketID) {
                    ForEach(model.snapshot?.buckets ?? []) { bucket in
                        Text(bucket.limitName ?? bucket.id).tag(bucket.id)
                    }
                }
            }
            Picker("显示模式", selection: $model.mode) {
                ForEach(DisplayMode.allCases, id: \.rawValue) { Text($0.title).tag($0) }
            }
            Text(model.mode == .follow ? "跟随 Codex 移动与显隐；切换到其他应用时收起。" : (model.mode == .always ? "Codex 最小化或隐藏后，组件仍然置顶显示。" : "作为普通窗口显示，不覆盖其他应用。"))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("窗口位置", selection: Binding(get: { model.isAttached }, set: { requested in
                guard requested != model.isAttached else { return }
                if requested { model.onAttach?() } else { model.onDetach?() }
            })) {
                Text("吸附当前 Codex").tag(true).disabled(!model.canAttach)
                Text("自由移动").tag(false)
            }
            Text(model.attachmentLabel).font(.system(size: 11)).foregroundStyle(.secondary)
            HStack {
                Text(model.snapshot?.availableResetCredits.map { "重置卡 \($0) 张" } ?? "重置卡 —")
                Spacer()
                Button("立即刷新") { model.refresh() }.disabled(model.refreshing)
            }.font(.system(size: 11)).controlSize(.small)
            Divider()
            Picker("自动刷新", selection: $model.interval) {
                Text("30 秒").tag(30.0); Text("1 分钟").tag(60.0); Text("2 分钟").tag(120.0); Text("5 分钟").tag(300.0)
            }
            Toggle("登录后自动启动", isOn: Binding(get: { model.loginEnabled }, set: { model.setLogin($0) }))
                .toggleStyle(.switch).controlSize(.small)
            if let message = model.loginMessage {
                Text(message).font(.system(size: 11)).foregroundStyle(.orange)
                Button("打开系统登录项") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = model.error { Text(error).font(.system(size: 11)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Divider()
            HStack {
                Button("收起到菜单栏") { model.settingsOpen = false; model.onDismiss?() }
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
            }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 300)
        .preferredColorScheme(model.theme.colorScheme)
        .onAppear { model.updateLoginStatus() }
    }
}
