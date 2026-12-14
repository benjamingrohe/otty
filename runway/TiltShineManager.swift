import SwiftUI
import CoreMotion

/// Drives a card's shine-highlight position from real device tilt, using
/// CoreMotion's device attitude (roll/pitch) — the same underlying
/// mechanism behind Apple Card's titanium shimmer. A small, standalone,
/// reusable class rather than baked into the card itself, so any other
/// "premium surface" could reuse it later.
///
/// Two constraints this is built around:
/// - Doesn't work in the Simulator (no real gyroscope) — the highlight
///   simply stays at its static resting position there, which is expected
///   behavior, not a bug to chase.
/// - Respects Reduce Motion: never starts device-motion updates when
///   UIAccessibility.isReduceMotionEnabled is true, since a motion-reactive
///   effect is exactly what that setting exists to suppress.
@Observable
final class TiltShineManager {
    private let motionManager = CMMotionManager()

    /// Normalized roughly -1...1 offsets mapping device roll/pitch to a
    /// highlight position shift. (0, 0) is the resting/default position —
    /// stays there whenever motion updates aren't running at all.
    var xOffset: Double = 0
    var yOffset: Double = 0

    private var isActive = false

    func start() {
        guard !isActive else { return }
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        guard motionManager.isDeviceMotionAvailable else { return }
        isActive = true
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            // Roll and pitch are in radians; clamp to a modest range so a
            // natural, small phone tilt already reaches the full effect
            // range, rather than requiring an exaggerated tilt to notice.
            let clampedRoll = max(-0.3, min(0.3, motion.attitude.roll))
            let clampedPitch = max(-0.3, min(0.3, motion.attitude.pitch))
            self.xOffset = clampedRoll / 0.3
            self.yOffset = clampedPitch / 0.3
        }
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        motionManager.stopDeviceMotionUpdates()
    }
}
