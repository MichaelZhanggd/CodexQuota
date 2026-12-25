import AppKit
import QuotaCore

/// Shared presentation clock; both the actual window and clipping layout
/// receive one sample. No timer exists when the motion is settled.
final class DrawerAnimator {
    private weak var panel: NSWindow?
    private weak var model: AppModel?
    private var motion = DrawerMotion()
    private var base = CGRect.zero
    private var screen = CGRect.zero
    private var timer: Timer?
    private let automatic: Bool
    private let reduceMotionProvider: () -> Bool
    var isAnimating: Bool { motion.isAnimating }

    init(panel: NSWindow, model: AppModel, automatic: Bool = true,
         reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }) {
        self.panel = panel; self.model = model; self.automatic = automatic; reduceMotionProvider = reduceMotion
    }

    func update(base: CGRect, screen: CGRect, now: TimeInterval = ProcessInfo.processInfo.systemUptime,
                reduceMotion: Bool? = nil,
                immediate: Bool = false) {
        guard let model else { stop(); return }
        self.base = base; self.screen = screen
        let target = DrawerReveal.endpoint(section: model.drawer.section, base: base, screen: screen)
        // A changed viewport for the same section is screen/target geometry,
        // not a new user click. Reposition safely rather than animate an
        // oversized stale viewport or restart every tracking poll.
        let old = motion.destination
        let viewportChanged = old.settings > 0 && target.settings > 0 && old.settings != target.settings
        let safeSettings = DrawerGeometry.addedHeight(base: base, section: .settings, screen: screen)
        let unsafeRetreat = motion.presentation.settings > safeSettings
        let cannotFitPresentation = motion.presentation.total + base.height > screen.height
        motion.request(target, now: now, immediate: immediate || (reduceMotion ?? reduceMotionProvider()) ||
                       viewportChanged || cannotFitPresentation || unsafeRetreat)
        render()
        if motion.isAnimating { startTimer() } else { stop() }
    }

    func tick(now: TimeInterval, reduceMotion: Bool = false) {
        if reduceMotion { motion.request(motion.destination, now: now, immediate: true) }
        else { motion.advance(now: now) }
        render()
        if !motion.isAnimating { stop() }
    }

    private func render() {
        guard let panel, let model else { stop(); return }
        let sample = motion.presentation
        let frame = sample.frame(base: base, screen: screen)
        guard model.drawerPresentation != sample || panel.frame != frame else { return }
        if model.drawerPresentation != sample { model.drawerPresentation = sample }
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        // The SwiftUI host receives the same sample before the actual frame
        // changes; its physical layout is clipped to the host bounds.
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
    }

    private func startTimer() {
        guard automatic, timer == nil else { return }
        let next = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.tick(now: ProcessInfo.processInfo.systemUptime, reduceMotion: self.reduceMotionProvider())
        }
        timer = next
        RunLoop.main.add(next, forMode: .common)
    }

    private func stop() { timer?.invalidate(); timer = nil }
    deinit { stop() }
}
