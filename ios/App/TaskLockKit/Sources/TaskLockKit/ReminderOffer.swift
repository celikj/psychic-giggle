import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
public final class ReminderOffer {
    private static let keysRead: Set<String> = Set([StoredKey.notificationsEnabled, .notifPrompted, .reminderOfferClosed].map(\.rawKey))

    public private(set) var unanswered = false

    private let store: PersistedStore
    private let reminders: ReminderScheduler
    @ObservationIgnored private var observation: PersistedStore.Observation?

    public init(store: PersistedStore = .shared, reminders: ReminderScheduler) {
        self.store = store
        self.reminders = reminders
        readStore()
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.readStore() }
            } else {
                Task { @MainActor in self?.readStore() }
            }
        }
    }

    private func readStore() {
        unanswered = store.value(Bool.self, for: .notificationsEnabled) == nil
            && store.value(Bool.self, for: .notifPrompted) != true
            && store.value(Bool.self, for: .reminderOfferClosed) != true
    }

    public func isShown(setupComplete: Bool, lockingItemOpen: Bool) -> Bool {
        unanswered && setupComplete && lockingItemOpen && reminders.permissionKnown && reminders.permission == .prompt
    }

    public func dismiss() {
        Self.close(in: store)
        unanswered = false
    }

    public func turnOn() async {
        dismiss()
        await reminders.setEnabled(true, source: .today)
    }

    public static func close(in store: PersistedStore) {
        try? store.write(true, for: .reminderOfferClosed)
    }
}

struct ReminderOfferCard: View {
    let offer: ReminderOffer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                AppIcon.image("bell")
                    .foregroundStyle(Palette.accent)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Palette.accent.opacity(0.15)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(TasksText.reminderOfferTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(TasksText.reminderOfferBody)
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 8) {
                Button(DailiesText.notNow) { offer.dismiss() }
                    .secondaryButtonStyle()
                    .frame(maxWidth: .infinity)
                Button(DailiesText.remindMe) { Task { await offer.turnOn() } }
                    .prominentButtonStyle()
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .background(CardSurface(radius: 16))
    }
}
