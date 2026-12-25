import AppKit
import SwiftUI

struct SettingsChoice: Equatable {
    let id: String
    let title: String
    var enabled = true
}

/// Native popup menus must finish their own mouse/keyboard tracking before the
/// drawer interprets temporary key-window changes as a dismissal.
final class SettingsPopUpButton: NSPopUpButton, NSMenuDelegate {
    weak var model: AppModel?
    private var trackingDepth = 0
    private var trackingEpoch: UInt64?
    private var renderedChoices: [SettingsChoice] = []
    private var desiredChoices: [SettingsChoice] = []
    private var desiredSelection = ""
    var trackingMenu: Bool { trackingDepth > 0 }

    func configure(choices: [SettingsChoice], selected: String) {
        desiredChoices = choices
        desiredSelection = selected
        if !trackingMenu { applyConfiguration() }
    }

    private func applyConfiguration() {
        if renderedChoices != desiredChoices {
            renderedChoices = desiredChoices
            removeAllItems()
            menu?.autoenablesItems = false
            for choice in desiredChoices {
                addItem(withTitle: choice.title)
                lastItem?.representedObject = choice.id
                lastItem?.isEnabled = choice.enabled
            }
        }
        if let item = itemArray.first(where: { ($0.representedObject as? String) == desiredSelection }) { select(item) }
        menu?.delegate = self
    }

    private func beginTracking() {
        trackingDepth += 1
        if trackingDepth == 1 { trackingEpoch = model?.beginSettingsMenu() }
    }
    private func endTracking() {
        guard trackingDepth > 0 else { return }
        trackingDepth -= 1
        if trackingDepth == 0 {
            let epoch = trackingEpoch
            trackingEpoch = nil
            // Let AppKit deliver the selected item action and restore its key
            // window before releasing protection/rebuilding menu contents.
            // An old callback cannot affect a newly opened drawer (epoch).
            DispatchQueue.main.async { [weak self, weak model] in
                model?.endSettingsMenu(epoch)
                if let self, !self.trackingMenu { self.applyConfiguration() }
            }
        }
    }
    override func mouseDown(with event: NSEvent) {
        beginTracking(); defer { endTracking() }
        super.mouseDown(with: event)
    }
    override func performClick(_ sender: Any?) {
        beginTracking(); defer { endTracking() }
        super.performClick(sender)
    }
    override func keyDown(with event: NSEvent) {
        beginTracking(); defer { endTracking() }
        super.keyDown(with: event)
    }
    func menuWillOpen(_ menu: NSMenu) { beginTracking() }
    func menuDidClose(_ menu: NSMenu) { endTracking() }
    deinit { if trackingDepth > 0 { model?.endSettingsMenu(trackingEpoch) } }
}

struct SettingsPicker: NSViewRepresentable {
    let model: AppModel
    let label: String
    let choices: [SettingsChoice]
    let selected: String
    let choose: (String) -> Void
    final class Coordinator: NSObject {
        var choose: ((String) -> Void)?
        @objc func changed(_ sender: NSPopUpButton) {
            if let item = sender.selectedItem, item.isEnabled, let id = item.representedObject as? String { choose?(id) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> SettingsPopUpButton {
        let button = SettingsPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        button.target = context.coordinator
        button.action = #selector(Coordinator.changed(_:))
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }
    func updateNSView(_ button: SettingsPopUpButton, context: Context) {
        button.model = model; context.coordinator.choose = choose
        button.setAccessibilityLabel(label)
        button.configure(choices: choices, selected: selected)
    }
}

struct SettingsThemeControl: NSViewRepresentable {
    let selection: PanelTheme
    let choose: (PanelTheme) -> Void
    final class Coordinator: NSObject {
        var choose: ((PanelTheme) -> Void)?
        @objc func changed(_ sender: NSSegmentedControl) {
            if PanelTheme.allCases.indices.contains(sender.selectedSegment) { choose?(PanelTheme.allCases[sender.selectedSegment]) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: PanelTheme.allCases.map(\.title), trackingMode: .selectOne,
                                         target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        control.controlSize = .small
        control.segmentDistribution = .fillEqually
        control.setAccessibilityLabel("主题")
        return control
    }
    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.choose = choose
        control.selectedSegment = PanelTheme.allCases.firstIndex(of: selection) ?? 0
    }
}

struct SettingsSwitch: NSViewRepresentable {
    let label: String
    let isOn: Bool
    let change: (Bool) -> Void
    final class Coordinator: NSObject {
        var change: ((Bool) -> Void)?
        @objc func changed(_ sender: NSSwitch) { change?(sender.state == .on) }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSSwitch {
        let control = NSSwitch()
        control.controlSize = .small
        control.target = context.coordinator
        control.action = #selector(Coordinator.changed(_:))
        return control
    }
    func updateNSView(_ control: NSSwitch, context: Context) {
        context.coordinator.change = change
        control.state = isOn ? .on : .off
        control.setAccessibilityLabel(label)
    }
}

struct SettingsActionButton: NSViewRepresentable {
    let title: String
    var enabled = true
    var quiet = false
    let action: () -> Void
    final class Coordinator: NSObject {
        var action: (() -> Void)?
        @objc func pressed() { action?() }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: title, target: context.coordinator, action: #selector(Coordinator.pressed))
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        button.bezelStyle = .rounded
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        button.title = title
        button.isEnabled = enabled
        button.setAccessibilityLabel(title)
    }
}
