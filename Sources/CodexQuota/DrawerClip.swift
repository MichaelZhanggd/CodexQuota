import AppKit
import SwiftUI
import QuotaCore

protocol DrawerClipInspection {
    var clipVisibleHeight: CGFloat { get }
    var clipFullHeight: CGFloat { get }
    var clipAcceptsInput: Bool { get }
}

/// AppKit clipping boundary for real native controls as well as SwiftUI.
/// The child keeps its full layout size; only the enclosing reveal changes.
struct DrawerClip<Content: View>: NSViewRepresentable {
    let fullHeight: CGFloat
    let interactive: Bool
    let model: AppModel
    let section: DrawerSection
    let content: Content

    func makeNSView(context: Context) -> ClippedDrawerHost<Content> {
        ClippedDrawerHost(content: content, fullHeight: fullHeight, interactive: interactive, model: model, section: section)
    }
    func updateNSView(_ view: ClippedDrawerHost<Content>, context: Context) {
        view.update(content: content, fullHeight: fullHeight, interactive: interactive)
    }
}

final class ClippedDrawerHost<Content: View>: NSView, DrawerClipInspection {
    private let host: NSHostingView<Content>
    private var fullHeight: CGFloat
    private var interactive: Bool
    private weak var model: AppModel?
    private let section: DrawerSection
    var clipVisibleHeight: CGFloat { bounds.height }
    var clipFullHeight: CGFloat { host.frame.height }
    var clipAcceptsInput: Bool { interactive && model?.drawer.section == section }

    init(content: Content, fullHeight: CGFloat, interactive: Bool, model: AppModel, section: DrawerSection) {
        self.model = model
        self.section = section
        host = NSHostingView(rootView: content)
        self.fullHeight = fullHeight
        self.interactive = interactive
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        host.sizingOptions = []
        addSubview(host)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(content: Content, fullHeight: CGFloat, interactive: Bool) {
        host.rootView = content
        self.fullHeight = fullHeight
        self.interactive = interactive
        needsLayout = true
    }

    override func layout() {
        super.layout()
        host.frame = CGRect(x: 0, y: bounds.height - fullHeight, width: bounds.width, height: fullHeight)
    }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard clipAcceptsInput, bounds.contains(convert(point, from: superview)) else { return nil }
        return super.hitTest(point)
    }
    override func accessibilityChildren() -> [Any]? {
        clipAcceptsInput ? super.accessibilityChildren() : []
    }
    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        clipAcceptsInput ? super.accessibilityHitTest(point) : nil
    }
}
