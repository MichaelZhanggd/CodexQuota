import Foundation

/// Presentation only. Never persisted or used to reconstruct the dock anchor.
public struct DrawerReveal: Equatable {
    public var session: CGFloat = 0
    public var weekly: CGFloat = 0
    public var settings: CGFloat = 0
    /// Full uncompressed settings viewport, retained until its exit is clipped away.
    public var settingsContentHeight: CGFloat = 0

    public static let closed = Self()
    public var upper: CGFloat { session + weekly }
    public var total: CGFloat { upper + settings }

    public func height(for section: DrawerSection) -> CGFloat {
        switch section {
        case .reset(.session): return session
        case .reset(.weekly): return weekly
        case .settings: return settings
        }
    }

    public static func endpoint(section: DrawerSection?, base: CGRect, screen: CGRect) -> Self {
        let height = DrawerGeometry.addedHeight(base: base, section: section, screen: screen)
        switch section {
        case .reset(.session): return Self(session: height)
        case .reset(.weekly): return Self(weekly: height)
        case .settings: return Self(settings: height, settingsContentHeight: height)
        case nil: return .closed
        }
    }

    public func frame(base: CGRect, screen: CGRect) -> CGRect {
        guard total > 0 else { return base }
        let frame = CGRect(x: base.minX, y: base.minY - settings,
                           width: base.width, height: base.height + total)
        return Attachment.fit(frame, in: screen)
    }

    func interpolate(to other: Self, progress: CGFloat) -> Self {
        if progress <= 0 { return self }
        if progress >= 1 { return other }
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
        return Self(session: lerp(session, other.session), weekly: lerp(weekly, other.weekly),
                    settings: lerp(settings, other.settings),
                    settingsContentHeight: max(settingsContentHeight, other.settingsContentHeight))
    }
}

/// One retargetable monotonic transition, with no scheduled completion closures.
/// The first frame of a new request is exactly the last displayed sample.
public struct DrawerMotion {
    private struct Segment {
        let from: DrawerReveal
        let to: DrawerReveal
        let started: TimeInterval
        let duration: TimeInterval
    }

    public private(set) var presentation = DrawerReveal.closed
    public private(set) var destination = DrawerReveal.closed
    private var segment: Segment?
    public var isAnimating: Bool { segment != nil }
    public init() {}

    public mutating func request(_ target: DrawerReveal, now: TimeInterval, immediate: Bool = false) {
        if immediate {
            presentation = target; destination = target; segment = nil
            return
        }
        guard target != destination else { return }
        destination = target
        segment = nil
        start(at: now)
    }

    private mutating func start(at time: TimeInterval) {
        guard presentation != destination else { segment = nil; return }
        let crossDirection = (presentation.upper > 0 && destination.settings > 0) ||
                             (presentation.settings > 0 && destination.upper > 0)
        let to: DrawerReveal = crossDirection ? .closed : destination
        let settings = presentation.settings > 0 || to.settings > 0
        let opening = to.total >= presentation.total
        let standard = settings ? (opening ? 0.245 : 0.180) : (opening ? 0.200 : 0.150)
        let extent = settings ? max(1, presentation.settingsContentHeight, to.settingsContentHeight) : DrawerGeometry.height
        let distance = max(abs(to.session - presentation.session), abs(to.weekly - presentation.weekly),
                           abs(to.settings - presentation.settings))
        let fraction = min(1, max(0.16, distance / extent))
        segment = Segment(from: presentation, to: to, started: time, duration: standard * Double(fraction))
    }

    public mutating func advance(now: TimeInterval) {
        // A delayed frame may cross the neutral point; consume the elapsed
        // time in the next stage instead of waiting an extra empty frame.
        while let phase = segment {
            let elapsed = max(0, now - phase.started)
            if elapsed + 0.000_001 >= phase.duration {
                presentation = phase.to
                segment = nil
                if presentation != destination { start(at: phase.started + phase.duration); continue }
                return
            }
            let t = CGFloat(elapsed / phase.duration)
            // Mild initial response, then a smooth accelerate/decelerate
            // curve with zero terminal velocity. Monotone and no overshoot.
            let eased = t * t * (3 - 2 * t) + 0.35 * t * (1 - t) * (1 - t)
            presentation = phase.from.interpolate(to: phase.to, progress: eased)
            return
        }
    }
}
