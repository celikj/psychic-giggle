import SwiftUI

public enum Motion {
    public static let press: Animation = .spring(duration: pressSeconds, bounce: pressBounce)

    public static let slide: Animation = .spring(duration: slideSeconds, bounce: slideBounce)

    public static let follow: Animation = .interactiveSpring(response: 0.12, dampingFraction: 0.9)

    public static let pressSeconds: TimeInterval = 0.5
    public static let pressBounce: Double = 0.3

    public static let slideSeconds: TimeInterval = 0.3
    public static let slideBounce: Double = 0

    public static let check: Animation = .spring(duration: checkSeconds, bounce: checkBounce)

    public static let checkSeconds: TimeInterval = 0.2
    public static let checkBounce: Double = 0.5

    public static let complete: Animation = .easeInOut(duration: settleSeconds).delay(completeHoldSeconds)

    public static let completeHoldSeconds: TimeInterval = 0.2

    public static let unlock: Animation = press.delay(completeHoldSeconds + settleSeconds)

    public static let unlockOpenSeconds: TimeInterval = 0.65

    public static let blinkSeconds: TimeInterval = 0.09

    public static let quickSeconds: TimeInterval = 0.15

    public static let settleSeconds: TimeInterval = 0.2

    public static let easeSeconds: TimeInterval = 0.25

    public static let fillSeconds: TimeInterval = 0.7

    public static let ringSweepSeconds: TimeInterval = 0.4

    public static let ringSettleSeconds: TimeInterval = 0.4

    public static let stepOutSeconds: TimeInterval = 0.1

    public static let stepInSeconds: TimeInterval = 0.2

    public static let stepShift: Double = 20

    public static let frameSeconds: TimeInterval = 1.0 / 60

    public static let stepIn: Animation = .easeOut(duration: stepInSeconds)

    public static let stepOut: Animation = .easeIn(duration: stepOutSeconds)

    public static func step(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(stepIn.delay(stepOutSeconds)),
            removal: .opacity.animation(stepOut)
        )
    }

    public static let scroll: Animation = .default

    public static let flyStagger: TimeInterval = 0.025

    public static let fly: Animation = .spring(duration: 0.45, bounce: 0.28)

    public static let breathSeconds: TimeInterval = 4

    public static let breath: Animation = .easeInOut(duration: breathSeconds)

    public static let fade: Animation = .easeInOut(duration: settleSeconds)

    public static func faded(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : animation
    }

    public static func adjusted(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

extension AnyTransition {
    public static var fade: AnyTransition { .opacity.animation(Motion.fade) }

    public static var fadeIn: AnyTransition { .asymmetric(insertion: fade, removal: .identity) }

    public func orFade(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .fade : self
    }

    public func orFadeIn(_ reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .fadeIn : self
    }
}
