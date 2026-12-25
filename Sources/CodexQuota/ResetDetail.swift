import AppKit
import SwiftUI
import QuotaCore

/// No global keyboard monitor: only mouse-down events while the drawer is open.
/// Global mouse monitors observe other applications' clicks without retaining
/// positions, contents or modifier state. Local Esc is handled only if received.
final class ResetDrawerMonitor {
    private var lifecycle = DrawerMonitorState()
    private var localInput: Any?
    private var outsideInput: Any?

    func sync(expanded: Bool, panel: NSWindow, model: AppModel) {
        switch lifecycle.sync(expanded: expanded) {
        case .install:
            localInput = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { [weak panel, weak model] event in
                guard let panel, let model else { return event }
                return Self.routeLocal(event, panel: panel, model: model)
            }
            outsideInput = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak model] _ in
                model?.receiveDrawerInput(.externalClick)
            }
        case .remove: remove()
        case .none: break
        }
    }

    static func routeLocal(_ event: NSEvent, panel: NSWindow, model: AppModel) -> NSEvent? {
        guard model.drawer.isExpanded else { return event }
        if event.type == .keyDown {
            if event.keyCode == 53 {
                if model.isTrackingSettingsMenu { return event }
                model.receiveDrawerInput(.escape); return nil
            }
        } else {
            // In-panel contextual clicks belong to QuotaPanel.sendEvent. Never
            // close and rebase the window before it captures the screen point.
            model.receiveDrawerInput(event.window === panel ? .insideClick : .outsideClick)
        }
        return event
    }

    private func remove() {
        if let localInput { NSEvent.removeMonitor(localInput) }
        if let outsideInput { NSEvent.removeMonitor(outsideInput) }
        localInput = nil; outsideInput = nil
    }
    deinit { remove() }
}

struct ResetDrawerView: View {
    @ObservedObject var model: AppModel
    let row: ResetRow
    let ink: Color
    let warning: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { time in
            let window = row.window(in: model.bucket)
            let state = ResetCountdown(deadline: window?.resetsAt, now: time.date)
            let stale = model.isStale(at: time.date) && window != nil
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock").accessibilityHidden(true)
                            Text("距重置")
                        }
                        if stale {
                            Text("数据已过期").font(.system(size: 9)).foregroundStyle(warning)
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ink.opacity(0.76))
                    Spacer(minLength: 5)
                    Text(Self.title(state))
                        .font(.system(size: state == .unknown || state == .waiting ? 15 : 18, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.65)
                        .foregroundStyle(ink)
                }
                HStack(spacing: 8) {
                    Text("本地时间").foregroundStyle(ink.opacity(0.72))
                    Spacer(minLength: 3)
                    if state != .unknown, let epoch = window?.resetsAt {
                        Text(Date(timeIntervalSince1970: epoch), format: .dateTime.year().month().day().hour().minute())
                            .monospacedDigit().minimumScaleFactor(0.8).foregroundStyle(ink)
                    } else { Text("未获取").foregroundStyle(ink.opacity(0.72)) }
                }
                .font(.system(size: 10))
            }
            .font(.system(size: 11))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: DrawerGeometry.height - 8)
            .background(ink.opacity(scheme == .dark ? 0.06 : 0.035),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(ink.opacity(scheme == .dark ? 0.12 : 0.09))
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(row.rawValue) 重置详情")
            .accessibilityValue("\(Self.title(state))\(stale ? "，数据已过期" : "")；本地时间 \(window?.resetsAt.flatMap({ state == .unknown ? nil : Date(timeIntervalSince1970: $0).formatted() }) ?? "未获取")")
        }
        .frame(height: DrawerGeometry.height)
        .opacity(visible || reduceMotion ? 1 : 0)
        .onAppear {
            // The frame has already snapped to its derived geometry. Fade just
            // the new inset, so rapid switching/polling never races a frame animation.
            if reduceMotion { visible = true }
            else { withAnimation(.easeOut(duration: 0.18)) { visible = true } }
        }
    }

    private static func title(_ state: ResetCountdown) -> String {
        switch state {
        case .unknown: return "重置时间未知"
        case .waiting: return "等待额度更新"
        case .remaining(let seconds):
            let days = seconds / 86400, hours = seconds / 3600 % 24, mins = seconds / 60 % 60
            if days > 0 { return "\(days)天 \(hours)时 \(mins)分" }
            if hours > 0 { return "\(hours)时 \(mins)分 \(seconds % 60)秒" }
            return "\(mins)分 \(seconds % 60)秒"
        }
    }
}
