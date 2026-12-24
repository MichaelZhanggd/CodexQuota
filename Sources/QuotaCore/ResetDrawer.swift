import Foundation

public enum ResetRow: String, Equatable {
    case session = "Session", weekly = "Weekly"
    public func window(in bucket: QuotaBucket?) -> QuotaWindow? {
        self == .session ? bucket?.primary : bucket?.secondary
    }
}

public struct ResetDrawerState: Equatable {
    public private(set) var row: ResetRow?
    public init() {}
    public mutating func toggle(_ row: ResetRow) { self.row = self.row == row ? nil : row }
    public mutating func close() { row = nil }
}

public enum DrawerGeometry {
    public static let height: CGFloat = 72
    /// The displayed frame is never used to reconstruct the base. At the top of
    /// a screen we move only the transient displayed rectangle enough to fit.
    public static func displayFrame(base: CGRect, expanded: Bool, screen: CGRect) -> CGRect {
        guard expanded else { return base }
        return Attachment.fit(CGRect(origin: base.origin, size: CGSize(width: base.width, height: base.height + height)), in: screen)
    }
}

public enum DrawerInput {
    case insideClick, outsideClick, menu, escape, otherKey, lostFocus
    public var shouldClose: Bool {
        switch self {
        case .insideClick, .otherKey: return false
        default: return true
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
