import Foundation

/// Keep a crossed drag threshold latched through mouse-up, even if the pointer returns.
public struct QuotaPress {
    public enum Action: Equatable { case none, click, shake, beginMove, move, endMove }
    private var start: CGPoint?
    private var locked = false
    private var crossed = false
    public init() {}
    public mutating func begin(at point: CGPoint, locked: Bool) {
        start = point; self.locked = locked; crossed = false
    }
    public mutating func move(to point: CGPoint) -> Action {
        guard let start else { return .none }
        if crossed { return locked ? .none : .move }
        guard hypot(point.x - start.x, point.y - start.y) >= 4 else { return .none }
        crossed = true
        return locked ? .shake : .beginMove
    }
    public mutating func finish() -> Action {
        guard start != nil else { return .none }
        defer { start = nil; crossed = false }
        return crossed ? (locked ? .none : .endMove) : .click
    }
}

public enum ResetCountdown: Equatable {
    case unknown, waiting, remaining(Int)
    public init(deadline: Double?, now: Date) {
        guard let deadline, deadline.isFinite, (1...253402300799).contains(deadline) else {
            self = .unknown; return
        }
        let seconds = ceil(deadline - now.timeIntervalSince1970)
        guard seconds < Double(Int.max), seconds.isFinite else { self = .unknown; return }
        self = seconds <= 0 ? .waiting : .remaining(Int(seconds))
    }
}
