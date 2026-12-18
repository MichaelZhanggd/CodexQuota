import AppKit
import SwiftUI
import QuotaCore

/// The panel deliberately has no title bar. Drag either quota row; the context
/// row opens settings.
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
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 15)) { tick in
                VStack(spacing: 0) {
                    quotaRow("Session", window: model.bucket?.primary, threshold: 30, now: tick.date)
                    quotaRow("Weekly", window: model.bucket?.secondary, threshold: 20, now: tick.date)
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 11)
            Rectangle().fill(ink.opacity(dark ? 0.18 : 0.11)).frame(height: 1)
            contextRow.padding(.vertical, 8)
        }
        .font(.system(size: 12, weight: .regular, design: .monospaced))
        .lineLimit(1)
        .frame(width: Self.panelSize.width, height: Self.panelSize.height)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ink.opacity(dark ? 0.18 : 0.13), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private func quotaRow(_ title: String, window: QuotaWindow?, threshold: Int, now: Date) -> some View {
        let stale = model.isStale(at: now)
        let percent = window?.remainingPercent
        let color = (percent.map { $0 < threshold } == true) ? warning : ink
        let value = percent.map { "\($0)%" } ?? "—"
        let reset = window?.resetText(now: now) ?? (model.error ?? "等待读取额度")
        let hint = "\(window?.title ?? title) · 剩余 \(value) · \(reset)"
            + (stale && window != nil ? " · 数据已过期" : "") + "\n竖线是周期剩余时间比例 · 拖动可移动面板"
        return HStack(spacing: 10) {
            Text(title).frame(width: 56, alignment: .leading).foregroundStyle(muted)
            bar(fill: percent.map { Double($0) / 100 }, tint: color,
                marker: window?.remainingTimeFraction(at: now))
            Text(value).fontWeight(.medium).foregroundStyle(color).frame(width: 34, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .frame(height: 26)
        .opacity(stale && window != nil ? 0.55 : 1)
        .overlay(alignment: .leading) {
            if stale && (model.error != nil || window != nil) {
                Circle().fill(warning).frame(width: 5, height: 5).padding(.leading, 8)
            }
        }
        .overlay {
            DragHandle(start: { model.onDragStart?() }, end: { model.onDragEnd?() }, tooltip: hint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(hint))
    }

    private var contextRow: some View {
        let usage = model.contextUsage
        let missing = model.localContextEnabled ? "—" : "点击设置"
        let help = model.liveContext != nil ? "Codex 最近推送的上下文用量" :
            (model.localContextEnabled ? "最近更新的本地会话，可能不是前台窗口" : "未收到实时用量。点此可选择读取最近的本地会话。")
        return Button { model.settingsOpen.toggle() } label: {
            HStack(spacing: 10) {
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
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .onHover { hovering = $0 }
        .help(help + "\n点击打开组件设置")
        .accessibilityLabel("上下文，打开组件设置")
        .accessibilityValue(Text(usage?.label ?? "暂无读数"))
        .accessibilityHint(Text(help))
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

private struct DragHandle: NSViewRepresentable {
    let start: () -> Void
    let end: () -> Void
    let tooltip: String
    func makeNSView(context: Context) -> Handle { let view = Handle(); view.start = start; view.end = end; view.toolTip = tooltip; return view }
    func updateNSView(_ nsView: Handle, context: Context) {
        nsView.start = start; nsView.end = end
        if nsView.toolTip != tooltip { nsView.toolTip = tooltip }
    }
    final class Handle: NSView {
        var start: (() -> Void)?
        var end: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) {
            start?(); NSCursor.closedHand.push(); window?.performDrag(with: event); NSCursor.pop(); end?()
        }
    }
}
