import AppKit
import SwiftUI
import QuotaCore

/// Click a quota row for its reset time, or drag when unlocked. Context opens settings.
struct SidebarView: View {
    static let panelSize = CGSize(width: 296, height: 116)

    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false

    private var dark: Bool { scheme == .dark }
    private var ink: Color { dark ? Color(red: 0.91, green: 0.90, blue: 0.94) : Color(red: 0.29, green: 0.25, blue: 0.30) }
    private var muted: Color { ink.opacity(dark ? 0.76 : 0.81) }
    private var warning: Color { dark ? Color(red: 1, green: 0.73, blue: 0.39) : Color(red: 0.66, green: 0.34, blue: 0.04) }
    private var surface: Color { dark ? Color(red: 0.145, green: 0.143, blue: 0.16) : Color(red: 0.932, green: 0.936, blue: 0.942) }

    var body: some View {
        GeometryReader { geometry in
            let sample = model.drawerPresentation
            // AppKit may quantize to a backing pixel. Divide the real host's
            // revealed space using this same presentation sample to avoid gaps.
            let space = max(0, geometry.size.height - Self.panelSize.height)
            let ratio = sample.total > 0 ? space / sample.total : 0
            let sessionHeight = sample.session * ratio
            let weeklyHeight = sample.weekly * ratio
            let settingsHeight = sample.settings * ratio
            VStack(spacing: 0) {
                TimelineView(.periodic(from: .now, by: 15)) { tick in
                    VStack(spacing: 0) {
                        quotaRow(.session, window: model.bucket?.primary, threshold: 30, now: tick.date)
                        if sessionHeight > 0 { resetDrawer(.session, visible: sessionHeight) }
                        quotaRow(.weekly, window: model.bucket?.secondary, threshold: 20, now: tick.date)
                        if weeklyHeight > 0 { resetDrawer(.weekly, visible: weeklyHeight) }
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 11)
                Rectangle().fill(ink.opacity(dark ? 0.18 : 0.11)).frame(height: 1)
                contextRow.padding(.vertical, 8)
                if settingsHeight > 0 {
                    let full = sample.settingsContentHeight
                    let interactive = model.settingsControlsEnabled && abs(settingsHeight - full) <= 0.5
                    DrawerClip(fullHeight: full, interactive: interactive, model: model, section: .settings,
                               content: QuotaSettingsView(model: model, ink: ink, warning: warning, fullHeight: full)
                                .environment(\.colorScheme, scheme))
                        .frame(width: Self.panelSize.width, height: settingsHeight)
                        .accessibilityHidden(!interactive)
                }
            }
            .font(.system(size: 12, weight: .regular, design: .monospaced))
            .lineLimit(1)
            .frame(width: Self.panelSize.width, height: geometry.size.height, alignment: .top)
        }
        .frame(width: Self.panelSize.width)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ink.opacity(model.lockFlash ? 0.8 : (dark ? 0.18 : 0.13)), lineWidth: model.lockFlash ? 2 : 1)
                .allowsHitTesting(false)
        }
    }

    private func resetDrawer(_ row: ResetRow, visible: CGFloat) -> some View {
        let full = DrawerGeometry.height
        let interactive = model.drawer.row == row && abs(visible - full) <= 0.5
        return DrawerClip(fullHeight: full, interactive: interactive, model: model, section: .reset(row),
                          content: ResetDrawerView(model: model, row: row, ink: ink, warning: warning)
                            .environment(\.colorScheme, scheme))
            .frame(width: Self.panelSize.width, height: visible)
            .accessibilityHidden(!interactive)
    }

    private func quotaRow(_ row: ResetRow, window: QuotaWindow?, threshold: Int, now: Date) -> some View {
        let title = row.rawValue
        let stale = model.isStale(at: now)
        let percent = window?.remainingPercent
        let color = (percent.map { $0 < threshold } == true) ? warning : ink
        let value = percent.map { "\($0)%" } ?? "—"
        let reset = window?.resetText(now: now) ?? (model.error ?? "等待读取额度")
        let hint = "\(window?.title ?? title) · 剩余 \(value) · \(reset)"
            + (stale && window != nil ? " · 数据已过期" : "") + "\n竖线是周期剩余时间比例 · " + (model.drawer.row == row ? "单击收起" : "单击展开重置时间")
        return HStack(spacing: 10) {
            Text(title).frame(width: 56, alignment: .leading).foregroundStyle(muted)
            bar(fill: percent.map { Double($0) / 100 }, tint: color,
                marker: window?.remainingTimeFraction(at: now))
            Text(value).fontWeight(.medium).foregroundStyle(color).frame(width: 34, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .frame(height: 26)
        .accessibilityHidden(true)
        .opacity(stale && window != nil ? 0.55 : 1)
        .background {
            if model.drawer.row == row {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(ink.opacity(dark ? 0.065 : 0.045))
                    .padding(.horizontal, 8)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .leading) {
            if stale && (model.error != nil || window != nil) {
                Circle().fill(warning).frame(width: 5, height: 5).padding(.leading, 8)
            }
        }
        .overlay {
            QuotaRowInput(model: model, row: row, hint: hint)
        }

    }

    private var contextRow: some View {
        let usage = model.contextUsage
        let missing = model.localContextEnabled ? "—" : "点击设置"
        let help = model.liveContext != nil ? "Codex 最近推送的上下文用量" :
            (model.localContextEnabled ? "最近更新的本地会话，可能不是前台窗口" : "未收到实时用量。点此可选择读取最近的本地会话。")
        return HStack(spacing: 10) {
                Text("上下文").foregroundStyle(muted).fixedSize()
                bar(fill: usage?.fraction, tint: muted)
                Text(usage?.label ?? missing)
                    .foregroundStyle(usage == nil ? muted : ink).fontWeight(.medium)
                    .frame(minWidth: 88, alignment: .trailing)
                    .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(ink.opacity(hovering || model.settingsOpen ? 0.085 : 0.045),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        .accessibilityHidden(true)
        .overlay { ContextRowInput(model: model, hint: help, value: usage?.label ?? "暂无读数") }
        .padding(.horizontal, 8)
        .onHover { hovering = $0 }
    }

    private func bar(fill: Double?, tint: Color, marker: Double? = nil) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(dark ? 0.23 : 0.21)).frame(height: 3)
                if let fill, fill > 0 {
                    Capsule().fill(tint).frame(width: width * min(fill, 1), height: 3)
                }
                if let marker {
                    Rectangle().fill(ink.opacity(0.56)).frame(width: 1.5, height: 9)
                        .offset(x: max(0, width - 1.5) * marker)
                }
            }
            .frame(width: width, height: geometry.size.height, alignment: .leading)
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

private struct ContextRowInput: NSViewRepresentable {
    @ObservedObject var model: AppModel
    let hint: String
    let value: String
    func makeNSView(context: Context) -> ContextHitView { ContextHitView() }
    func updateNSView(_ view: ContextHitView, context: Context) {
        view.model = model
        view.toolTip = hint + (model.settingsOpen ? "\n点击收起组件设置" : "\n点击展开组件设置")
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel("上下文，\(model.settingsOpen ? "收起" : "展开")组件设置")
        view.setAccessibilityValue(value)
        view.setAccessibilityHelp(hint)
    }
}

final class ContextHitView: NSView {
    weak var model: AppModel?
    private var pressed = false
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = false }
        if pressed && bounds.contains(convert(event.locationInWindow, from: nil)) { model?.toggleSettings() }
    }
    override func accessibilityPerformPress() -> Bool {
        guard let model else { return false }
        model.toggleSettings(); return true
    }
    override func accessibilityPerformShowMenu() -> Bool {
        guard let panel = window as? QuotaPanel else { return false }
        return panel.presentContextMenu(at: convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil))
    }
}

private struct QuotaRowInput: NSViewRepresentable {
    @ObservedObject var model: AppModel
    let row: ResetRow
    let hint: String
    func makeNSView(context: Context) -> QuotaHitView { QuotaHitView() }
    func updateNSView(_ view: QuotaHitView, context: Context) {
        view.row = row
        if view.toolTip != hint { view.toolTip = hint }
        view.model = model
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        let expanded = model.drawer.row == row
        view.setAccessibilityLabel("\(row.rawValue)，\(expanded ? "收起" : "展开")重置详情")
        view.setAccessibilityValue("\(expanded ? "已展开" : "已收起")；\(hint)")
        view.window?.invalidateCursorRects(for: view)
    }
}

final class QuotaHitView: NSView {
    weak var model: AppModel?
    var row: ResetRow = .session
    private var press = QuotaPress()
    private var mouseOrigin = CGPoint.zero
    private var windowOrigin = CGPoint.zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: model?.isLockedToWindow == true ? .pointingHand : .openHand)
    }
    override func accessibilityPerformPress() -> Bool {
        guard let model, window != nil else { return false }
        model.toggleDrawer(row); return true
    }
    override func accessibilityPerformShowMenu() -> Bool {
        guard let panel = window as? QuotaPanel else { return false }
        return panel.presentContextMenu(at: convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil))
    }

    private func point(_ event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }
    override func mouseDown(with event: NSEvent) {
        guard let window, let model else { return }
        mouseOrigin = point(event)
        windowOrigin = window.frame.origin
        press.begin(at: mouseOrigin, locked: model.isLockedToWindow)
    }
    override func mouseDragged(with event: NSEvent) {
        let location = point(event)
        switch press.move(to: location) {
        case .shake:
            model?.closeDrawer(immediate: true); model?.onLockedDrag?()
        case .beginMove:
            model?.closeDrawer(immediate: true)
            // The displayed drawer may have shifted at the top of a screen.
            // Use the *restored* 116pt frame as the drag origin.
            if let window { windowOrigin = window.frame.origin }
            model?.onDragStart?()
            fallthrough
        case .move:
            window?.setFrameOrigin(CGPoint(x: windowOrigin.x + location.x - mouseOrigin.x,
                                           y: windowOrigin.y + location.y - mouseOrigin.y))
        default: break
        }
    }
    override func mouseUp(with event: NSEvent) {
        // A coalesced sequence can first cross the threshold on release.
        mouseDragged(with: event)
        switch press.finish() {
        case .click: model?.toggleDrawer(row)
        case .endMove: model?.onDragEnd?()
        default: break
        }
    }
}
