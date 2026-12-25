import Foundation

public enum ResetRow: String, Equatable {
    case session = "Session", weekly = "Weekly"
    public func window(in bucket: QuotaBucket?) -> QuotaWindow? {
        self == .session ? bucket?.primary : bucket?.secondary
    }
}

public enum DrawerSection: Equatable {
    case reset(ResetRow), settings
}

public struct ResetDrawerState: Equatable {
    public private(set) var section: DrawerSection?
    public var row: ResetRow? {
        if case .reset(let row) = section { return row }
        return nil
    }
    public var isExpanded: Bool { section != nil }
    public init() {}
    public mutating func toggle(_ row: ResetRow) { section = section == .reset(row) ? nil : .reset(row) }
    public mutating func toggleSettings() { section = section == .settings ? nil : .settings }
    public mutating func openSettings() { section = .settings }
    public mutating func close() { section = nil }
}

public enum DrawerGeometry {
    public static let height: CGFloat = 72
    public static let settingsHeight: CGFloat = 448

    public static func addedHeight(base: CGRect, section: DrawerSection?, screen: CGRect) -> CGFloat {
        switch section {
        case .settings: return max(0, min(settingsHeight, screen.height - base.height))
        case .reset: return height
        case nil: return 0
        }
    }

    public static func displayFrame(base: CGRect, section: DrawerSection?, screen: CGRect) -> CGRect {
        let added = addedHeight(base: base, section: section, screen: screen)
        guard added > 0 else { return base }
        return Attachment.fit(CGRect(origin: base.origin, size: CGSize(width: base.width, height: base.height + added)), in: screen)
    }
    /// The displayed frame is never used to reconstruct the base. At the top of
    /// a screen we move only the transient displayed rectangle enough to fit.
    public static func displayFrame(base: CGRect, expanded: Bool, screen: CGRect) -> CGRect {
        guard expanded else { return base }
        return Attachment.fit(CGRect(origin: base.origin, size: CGSize(width: base.width, height: base.height + height)), in: screen)
    }
}

public enum DrawerInput {
    case insideClick, outsideClick, externalClick, menu, escape, otherKey, lostFocus, appChanged
    public var shouldClose: Bool {
        switch self {
        case .insideClick, .otherKey: return false
        default: return true
        }
    }
}

/// Nestable native-control tracking. Local temporary menu windows and key
/// transitions are not external clicks; actual other-app input is deferred
/// until the control finishes its tracking loop.
public struct SettingsMenuProtection {
    private var depth = 0
    private var pendingExternal = false
    public var isTracking: Bool { depth > 0 }
    public init() {}
    public mutating func begin() { depth += 1 }
    public mutating func end() -> Bool {
        guard depth > 0 else { return false }
        depth -= 1
        guard depth == 0 else { return false }
        defer { pendingExternal = false }
        return pendingExternal
    }
    public mutating func reset() { depth = 0; pendingExternal = false }
    public mutating func shouldClose(for input: DrawerInput) -> Bool {
        guard isTracking else { return input.shouldClose }
        switch input {
        case .outsideClick, .escape, .lostFocus: return false
        case .externalClick, .appChanged: pendingExternal = true; return false
        default: return input.shouldClose
        }
    }
}

/// Idempotent monitor state: switching between two open rows must not install
/// another pair, and closing an already closed drawer must not remove twice.
public struct DrawerMonitorState {
    public enum Action: Equatable { case install, remove, none }
    private var active = false
    public init() {}
    public mutating func sync(expanded: Bool) -> Action {
        guard active != expanded else { return .none }
        active = expanded
        return expanded ? .install : .remove
    }
}
