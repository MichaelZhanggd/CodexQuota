import AppKit
import QuotaCore

/// One native menu for the entire panel. Pop up at the captured *screen* point
/// after folding the drawer; never forward a mouse event from its old frame.
final class PanelContextMenu: NSObject {
    private weak var model: AppModel?

    func show(model: AppModel, at screenPoint: CGPoint,
              present: (NSMenu, CGPoint) -> Void = { menu, point in
                  menu.popUp(positioning: nil, at: point, in: nil)
              }) {
        self.model = model
        model.receiveDrawerInput(.menu)
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, enabled: Bool = true) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.isEnabled = enabled
            menu.addItem(item)
            return item
        }
        _ = add("组件设置…", #selector(settings))
        _ = add("立即刷新", #selector(refresh))
        _ = add(model.isAttached ? "解除吸附" : "吸附当前 Codex", #selector(attachment),
                enabled: model.isAttached || model.canAttach)
        menu.addItem(.separator())
        for mode in DisplayMode.allCases {
            let item = add(mode.title, #selector(selectMode(_:)))
            item.representedObject = mode.rawValue
            item.state = model.mode == mode ? .on : .off
            item.image = NSImage(systemSymbolName: mode.symbol, accessibilityDescription: nil)
        }
        menu.addItem(.separator())
        _ = add("收起到菜单栏", #selector(dismiss))
        present(menu, screenPoint)
    }

    @objc private func settings() { model?.settingsOpen = true }
    @objc private func refresh() { model?.refresh() }
    @objc private func attachment() { model?.toggleAttachment() }
    @objc private func selectMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = DisplayMode(rawValue: raw) {
            model?.mode = mode
        }
    }
    @objc private func dismiss() { model?.onDismiss?() }
}
