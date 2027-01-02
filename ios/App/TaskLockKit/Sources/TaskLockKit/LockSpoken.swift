import SwiftUI

public enum LockSpoken {
    public enum State: Equatable, Sendable {
        case none
        case locked
        case open
        case paused
    }

    public static func words(from old: State, to new: State, left: Int) -> String? {
        guard old != new else { return nil }
        if new == .locked {
            guard left > 0 else { return BlockerText.appsLocked }
            return BlockerText.appsLocked + ". " + (left == 1 ? BlockerText.finishOneItem(left) : BlockerText.finishItems(left))
        }
        guard old == .locked else { return nil }
        return new == .open ? UnlockText.title + " " + UnlockText.subtitle : BlockerText.appsUnlocked
    }

    public static func countdownEnded(from old: Int, to new: Int) -> Bool {
        new == 0 && (1...2).contains(old)
    }
}

struct BlockerSpoken: ViewModifier {
    let model: BlockerModel

    private var state: LockSpoken.State {
        guard model.enabled, model.lock.hasLockingToday else { return .none }
        if model.allLockingDone, !model.calendarRuns { return .open }
        return model.emergencyActive ? .paused : .locked
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: state) { old, now in
                if let words = LockSpoken.words(from: old, to: now, left: model.lockingLeft) { Spoken.say(words, queued: true) }
            }
            .onChange(of: model.focusSecondsLeft) { old, now in
                if LockSpoken.countdownEnded(from: old, to: now) { Spoken.say(ReminderText.focusEndedTitle, queued: true) }
            }
    }
}
