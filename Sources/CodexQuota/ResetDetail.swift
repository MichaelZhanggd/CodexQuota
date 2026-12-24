import AppKit
import SwiftUI
import QuotaCore

enum ResetRow: String {
    case session = "Session", weekly = "Weekly"
    func window(in bucket: QuotaBucket?) -> QuotaWindow? { self == .session ? bucket?.primary : bucket?.secondary }
}

/// One popover for both rows. Semitransient leaves clicks on the source panel to
/// our own toggle/switch logic; AppKit dismisses when the user clicks elsewhere.
final class ResetDetailPresenter: NSObject, NSPopoverDelegate {
    private var current: NSPopover?
    private var selection: ResetRow?
    private var localInput: Any?

    func toggle(_ row: ResetRow, from anchor: NSView, model: AppModel) {
        let wasShowing = current?.isShown == true && selection == row
        close()
        guard !wasShowing, !model.settingsOpen, anchor.window != nil else { return }
        let popover = NSPopover()
        popover.behavior = .semitransient
        popover.animates = false
        popover.appearance = model.theme.appearance
        popover.delegate = self
        let content = NSHostingController(rootView: ResetDetailView(model: model, row: row))
        popover.contentViewController = content
        popover.contentSize = content.view.fittingSize
        current = popover
        selection = row
        // Keep the source application active; no makeKeyAndOrderFront or app activation.
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minX)
        guard popover.isShown else { close(); return }
        localInput = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self, weak anchor] event in
            if event.type == .keyDown && event.keyCode == 53 {
                self?.close(); return nil
            }
            if event.type == .rightMouseDown || (event.type == .leftMouseDown && event.window === anchor?.window &&
                !(event.window?.contentView?.hitTest(event.locationInWindow) is QuotaHitView)) {
                self?.close()
            }
            return event
        }
    }
    func close() {
        if let localInput { NSEvent.removeMonitor(localInput) }
        localInput = nil
        let old = current
        current = nil; selection = nil
        old?.delegate = nil; old?.close()
    }
    func popoverDidClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover, current === popover else { return }
        close()
    }
}

struct ResetDetailView: View {
    @ObservedObject var model: AppModel
    let row: ResetRow
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { time in
            let window = row.window(in: model.bucket)
            let state = ResetCountdown(deadline: window?.resetsAt, now: time.date)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    Text(row.rawValue).fontWeight(.semibold)
                    Text("· 额度重置").foregroundStyle(.secondary)
                    Spacer()
                    if model.isStale(at: time.date), window != nil {
                        Text("数据已过期").font(.caption2).foregroundStyle(.orange)
                    }
                }.font(.caption)
                switch state {
                case .remaining(let seconds):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("还剩").font(.caption).foregroundStyle(.secondary)
                        Text(Self.duration(seconds)).font(.system(size: 23, weight: .medium, design: .rounded)).monospacedDigit()
                    }
                case .unknown:
                    Text("重置时间未知").font(.headline)
                case .waiting:
                    Text("等待额度更新").font(.headline)
                }
                Divider()
                HStack {
                    Text("本地时间").foregroundStyle(.secondary)
                    Spacer()
                    if state != .unknown, let epoch = window?.resetsAt {
                        Text(Date(timeIntervalSince1970: epoch), format: .dateTime.year().month().day().hour().minute())
                            .monospacedDigit()
                    } else { Text("未获取").foregroundStyle(.secondary) }
                }.font(.caption)
            }
            .padding(14).frame(width: 250)
        }
        .preferredColorScheme(model.theme.colorScheme)
    }
    private static func duration(_ seconds: Int) -> String {
        let days = seconds / 86400, hours = seconds / 3600 % 24, mins = seconds / 60 % 60
        if days > 0 { return "\(days)天 \(hours)时 \(mins)分" }
        if hours > 0 { return "\(hours)时 \(mins)分 \(seconds % 60)秒" }
        return "\(mins)分 \(seconds % 60)秒"
    }
}
