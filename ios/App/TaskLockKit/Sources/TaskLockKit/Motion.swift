import SwiftUI

// The screens' one motion vocabulary (roadmap P3-07): the two springs, the
// durations and the Reduce Motion gate every native screen takes its
// animations from, so the pass's feel lives in one place, as the web layer's
// animation classes and its prefers-reduced-motion block do in
// src/index.css. Pure SwiftUI values and one pure helper: no UIKit (the
// Reduce Motion flag arrives as a parameter; each screen reads it with
// `@Environment(\.accessibilityReduceMotion)`), no state, nothing stored.
//
// The web layer's classes stay in src/index.css for the browser build until
// P3-08; nothing here reads them.

/// The motion the native screens animate with. Every screen passes
/// `Motion.adjusted(_:reduceMotion:)` the value of
/// `@Environment(\.accessibilityReduceMotion)`, so with Reduce Motion on each
/// change is a plain state change: no spring, no transition. Haptics are not
/// motion and stay (the web's rule keeps state, drops movement).
public enum Motion {
    // MARK: The springs

    /// The completion moments' spring: the overshoot the web's
    /// `animate-celebrate` class had (`cubic-bezier(0.34, 1.56, 0.64, 1)` at
    /// 0.5s), as a spring. The unlock celebration's appearance.
    public static let press: Animation = .spring(duration: pressSeconds, bounce: pressBounce)

    /// The slide moments' spring: what the web animated with its
    /// `animate-slide-up`, `animate-slide-in` and `animate-pop` classes (an
    /// ease of 0.3s and 0.25s) becomes here. Banners, sheets, the editors and
    /// the undo toast; the tab screens' other slides.
    public static let slide: Animation = .spring(duration: slideSeconds, bounce: slideBounce)

    /// The press spring's raw shape, pinned by the tests so a silent retune shows in CI.
    public static let pressSeconds: TimeInterval = 0.5
    public static let pressBounce: Double = 0.3

    /// The slide spring's raw shape, pinned by the tests so a silent retune shows in CI.
    public static let slideSeconds: TimeInterval = 0.3
    public static let slideBounce: Double = 0

    /// A to-do's check landing: small and quick, with one clear overshoot (about 16 percent of the travel, the top at about 0.12s).
    public static let check: Animation = .spring(duration: checkSeconds, bounce: checkBounce)

    /// The check spring's raw shape, pinned by the tests so a silent retune shows in CI.
    public static let checkSeconds: TimeInterval = 0.2
    public static let checkBounce: Double = 0.5

    /// A checked to-do leaving for its new place in the list: it stays under the finger for `completeHoldSeconds`, so
    /// the check is seen where it was made, then moves with the rows it passes. No overshoot.
    public static let complete: Animation = .easeInOut(duration: settleSeconds).delay(completeHoldSeconds)

    /// How long a checked to-do stays where it was. With the move after it, the whole moment is 0.4s.
    public static let completeHoldSeconds: TimeInterval = 0.2

    /// The unlock celebration's card: it waits until the row that opened the lock has landed, then springs in.
    public static let unlock: Animation = press.delay(completeHoldSeconds + settleSeconds)

    /// When the padlock on that card opens, counted from the check: the card is there to see by then.
    public static let unlockOpenSeconds: TimeInterval = 0.65

    // MARK: The durations

    /// The quick 0.15s corrections: the rows that shift aside under a drag to
    /// reorder, and the scanner's mismatch red.
    public static let quickSeconds: TimeInterval = 0.15

    /// The 0.2s settles: the tab content's cross-fade, a swipe's release back
    /// to rest, the strip's selected cell, the stats upsell.
    public static let settleSeconds: TimeInterval = 0.2

    /// The plain 0.25s ease the streak-saved toast and the web's
    /// `animate-slide-in`/`animate-pop` ran at; those moments are the `slide`
    /// spring now. Kept named so the number the classes used stays pinned.
    public static let easeSeconds: TimeInterval = 0.25

    /// The 0.7s fill of a progress bar that settles at its new percentage
    /// (the Blocker tab's unlock bar).
    public static let fillSeconds: TimeInterval = 0.7

    /// The Tasks tab's ring sweeping to a new percentage (0.4s): it starts with the check and ends as the row lands
    /// (`complete`'s hold and move).
    public static let ringSweepSeconds: TimeInterval = 0.4

    /// The Tasks tab's ring settling green when the day's locking is all done (0.4s).
    public static let ringSettleSeconds: TimeInterval = 0.4

    // MARK: The system's own

    /// The stats' calendar strip scrolling to its selected day: SwiftUI's own default animation, named so that it is one of the vocabulary and goes through the Reduce Motion gate like the rest (the final audit's F20).
    public static let scroll: Animation = .default

    // MARK: Reduce Motion

    /// The animation a state change uses, or nil when Reduce Motion is on
    /// (the web's `prefers-reduced-motion` rule: durations of 0.01ms, so the
    /// change happens and the movement does not). `withAnimation` and
    /// `.animation(_:value:)` both take the nil: a transition driven by it
    /// then does not run either, and a repeating animation never starts.
    public static func adjusted(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}
