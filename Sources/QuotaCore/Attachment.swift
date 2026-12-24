import Foundation
import CoreGraphics

public enum AttachmentToggleAction: Equatable {
    case attach, detach
    public static func next(isAttached: Bool) -> Self { isAttached ? .detach : .attach }
}

public enum DisplayMode: String, CaseIterable, Codable {
    case follow, always, normal
    public func shouldShow(targetVisible: Bool, targetActive: Bool) -> Bool {
        self != .follow || (targetVisible && targetActive)
    }
    public var title: String {
        switch self { case .follow: return "跟随 Codex"; case .always: return "始终置顶"; case .normal: return "普通窗口" }
    }
    public var symbol: String {
        switch self { case .follow: return "rectangle.on.rectangle"; case .always: return "pin"; case .normal: return "macwindow" }
    }
}

/// A window ID alone may outlive its owner; include the process's launch identity.
public struct AttachmentTargetID: Codable, Equatable {
    public let processID: Int32
    public let launchDate: Date?
    public let windowID: UInt32

    public init(processID: Int32, launchDate: Date?, windowID: UInt32) {
        self.processID = processID; self.launchDate = launchDate; self.windowID = windowID
    }
}

/// A detach may automatically move the panel away from two neighboring edges.
/// Remember the actual anchor independently of the temporary free frame.
public struct AttachmentMemory: Codable, Equatable {
    private struct SavedAnchor: Codable, Equatable {
        let anchor: Attachment
        let targetID: AttachmentTargetID
    }
    private var saved: SavedAnchor?
    public init() {}

    public mutating func detach(anchor: Attachment, from panel: CGRect, target: CGRect,
                                targetID: AttachmentTargetID, screen: CGRect) -> CGRect {
        saved = SavedAnchor(anchor: anchor, targetID: targetID)
        return anchor.detachedFrame(from: panel, target: target, screen: screen)
    }

    public mutating func userMoved() { saved = nil }

    public mutating func reattach(panel: CGRect, target: CGRect, targetID: AttachmentTargetID,
                                  screen: CGRect) -> Attachment {
        defer { saved = nil }
        if let saved, saved.targetID == targetID { return saved.anchor }
        return Attachment.reattach(panel: panel, target: target, screen: screen, nudgeDown: true)
    }
}

public struct Attachment: Codable, Equatable {
    public enum Edge: String, Codable { case left, right, top, bottom }
    public var edge: Edge
    public var offset: Double
    // Optional so pre-sidebar attachments keep their original edge offsets when decoded.
    private var centered: Bool?
    public static let centeredRight: Attachment = {
        var position = Attachment(edge: .right, offset: 0)
        position.centered = true
        return position
    }()
    public init(edge: Edge, offset: Double) { self.edge = edge; self.offset = offset }
    public static func snap(panel: CGRect, target: CGRect, screen: CGRect? = nil, threshold: Double = 28) -> Attachment? {
        var candidates: [(Double, Attachment)] = []
        if panel.maxY > target.minY && panel.minY < target.maxY {
            candidates.append((abs(panel.minX - target.maxX - 8), Attachment(edge: .right, offset: target.maxY - panel.maxY)))
            candidates.append((abs(panel.maxX - target.minX + 8), Attachment(edge: .left, offset: target.maxY - panel.maxY)))
            // Recognize inside placement only when frame() would use that same fallback.
            if let screen, target.maxX + 8 + panel.width > screen.maxX {
                candidates.append((abs(panel.maxX - target.maxX + 8), Attachment(edge: .right, offset: target.maxY - panel.maxY)))
            }
            if let screen, target.minX - 8 - panel.width < screen.minX {
                candidates.append((abs(panel.minX - target.minX - 8), Attachment(edge: .left, offset: target.maxY - panel.maxY)))
            }
        }
        if panel.maxX > target.minX && panel.minX < target.maxX {
            candidates.append((abs(panel.minY - target.maxY - 8), Attachment(edge: .top, offset: panel.minX - target.minX)))
            candidates.append((abs(panel.maxY - target.minY + 8), Attachment(edge: .bottom, offset: panel.minX - target.minX)))
            if let screen, target.maxY + 8 + panel.height > screen.maxY {
                candidates.append((abs(panel.maxY - target.maxY + 8), Attachment(edge: .top, offset: panel.minX - target.minX)))
            }
            if let screen, target.minY - 8 - panel.height < screen.minY {
                candidates.append((abs(panel.minY - target.minY - 8), Attachment(edge: .bottom, offset: panel.minX - target.minX)))
            }
        }
        guard let best = candidates.min(by: { $0.0 < $1.0 }), best.0 <= threshold else { return nil }
        return best.1
    }

    /// Explicit reattachment uses the closest usable edge, even outside the drag snap threshold.
    public static func reattach(panel: CGRect, target: CGRect, screen: CGRect, nudgeDown: Bool = false) -> Self {
        // Preserve the parallel position when it overlaps an edge. For diagonal
        // placement, project to the end of the edge rather than its extension.
        let y = min(target.maxY - 1, max(target.minY - panel.height + 1, panel.minY))
        let x = min(target.maxX - 1, max(target.minX - panel.width + 1, panel.minX))
        let verticalOffset = target.maxY - y - panel.height
        let horizontalOffset = x - target.minX
        let right = Self(edge: .right, offset: verticalOffset)
        let candidates = [
            right,
            Self(edge: .left, offset: verticalOffset),
            Self(edge: .top, offset: horizontalOffset),
            Self(edge: .bottom, offset: horizontalOffset)
        ]
        func movement(_ candidate: Self) -> CGFloat {
            let anchored = candidate.frame(target: target, size: panel.size, screen: screen)
            return hypot(anchored.minX - panel.minX, anchored.minY - panel.minY)
        }
        var best = candidates.min { movement($0) < movement($1) } ?? right
        if nudgeDown && (best.edge == .left || best.edge == .right) {
            best.offset = min(target.height - 1, best.offset + 12)
        }
        return best
    }

    public func frame(target: CGRect, size: CGSize, screen: CGRect) -> CGRect {
        var origin: CGPoint
        switch edge {
        case .right:
            let y = centered == true ? (target.midY - size.height / 2 - 12).rounded() : target.maxY - size.height - offset
            origin = CGPoint(x: target.maxX + 8, y: y)
            if origin.x + size.width > screen.maxX { origin.x = target.maxX - size.width - 8 }
        case .left:
            origin = CGPoint(x: target.minX - size.width - 8, y: target.maxY - size.height - offset)
            if origin.x < screen.minX { origin.x = target.minX + 8 }
        case .top:
            origin = CGPoint(x: target.minX + offset, y: target.maxY + 8)
            if origin.y + size.height > screen.maxY { origin.y = target.maxY - size.height - 8 }
        case .bottom:
            origin = CGPoint(x: target.minX + offset, y: target.minY - size.height - 8)
            if origin.y < screen.minY { origin.y = target.minY + 8 }
        }
        return Self.fit(CGRect(origin: origin, size: size), in: screen)
    }
    public static func fit(_ rect: CGRect, in screen: CGRect) -> CGRect {
        CGRect(x: max(screen.minX, min(rect.minX, screen.maxX - rect.width)),
               y: max(screen.minY, min(rect.minY, screen.maxY - rect.height)),
               width: rect.width, height: rect.height)
    }
    public func detachedFrame(from panel: CGRect, target: CGRect, screen: CGRect) -> CGRect {
        var result = panel
        var nearby: Attachment? = self
        for _ in 0..<4 {
            guard let edge = nearby?.edge else { break }
            let inside = target.contains(CGPoint(x: result.midX, y: result.midY))
            switch edge {
            case .right: result.origin.x += inside ? -40 : 40
            case .left: result.origin.x += inside ? 40 : -40
            case .top: result.origin.y += inside ? -40 : 40
            case .bottom: result.origin.y += inside ? 40 : -40
            }
            result = Self.fit(result, in: screen)
            nearby = Self.snap(panel: result, target: target, screen: screen)
        }
        return result
    }
}
