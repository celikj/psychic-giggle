import Observation
import SwiftUI

@MainActor
@Observable
public final class ScheduleSnoozeFlow {
    public enum Context: Equatable {
        case deletion(id: String)
        case snooze(id: String)
    }

    public var deletionOffer: String?
    public var picking: String?
    public var duration = SnoozeDuration.standard
    public var confirmed: ScheduleSnooze?

    private let now: @Sendable () -> Date
    @ObservationIgnored public var apply: @MainActor (BlockerRules.ScheduleAction) -> Void = { _ in }

    @ObservationIgnored public var waits: @MainActor (BlockerRules.ScheduleAction) -> Bool = { _ in false }
    @ObservationIgnored private var held: BlockerRules.ScheduleAction?

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    public func askDelete(_ id: String) {
        deletionOffer = id
    }

    public func chooseSnooze() {
        guard let id = deletionOffer else { return }
        deletionOffer = nil
        start(id)
    }

    public func deleteAnyway() {
        guard let id = deletionOffer else { return }
        deletionOffer = nil
        apply(.delete(id: id))
    }

    public func cancelOffer() {
        deletionOffer = nil
    }

    public func start(_ id: String) {
        duration = .standard
        picking = id
    }

    public func confirm() {
        guard let id = picking else { return }
        let snooze = duration.snooze(from: now())
        let action = BlockerRules.ScheduleAction.snooze(id: id, snooze: snooze)
        guard !waits(action) else {
            held = action
            picking = nil
            return
        }
        picking = nil
        apply(action)
        confirmed = snooze
    }

    public func pickerClosed() {
        guard let action = held else { return }
        held = nil
        apply(action)
    }

    public func cancelPicker() {
        picking = nil
    }

    public func unsnooze(_ id: String) {
        apply(.snooze(id: id, snooze: nil))
    }
}

enum SnoozeText {
    static let offerTitle = String(localized: "snooze.offer.title", defaultValue: "Taking a break?")
    static let offerMessage = String(localized: "snooze.offer.message", defaultValue: "Instead of deleting this schedule, you can pause it. It turns itself back on when your break is over.")
    static let offerSnooze = String(localized: "snooze.offer.snooze", defaultValue: "Pause it for a while")
    static let offerDelete = String(localized: "snooze.offer.delete", defaultValue: "Delete it for good")
    static let cancel = String(localized: "snooze.cancel", defaultValue: "Cancel")

    static let pickerTitle = String(localized: "snooze.picker.title", defaultValue: "Pause for how long?")
    static let pickerDetail = String(localized: "snooze.picker.detail", defaultValue: "The schedule stays saved and turns back on by itself, or whenever you choose.")
    static let pickerForever = String(localized: "snooze.picker.forever", defaultValue: "Until I turn it back on")
    static func days(_ count: Int) -> String {
        count == 1
            ? String(localized: "snooze.picker.day", defaultValue: "1 day")
            : String(localized: "snooze.picker.days", defaultValue: "\(count) days")
    }
    static let pickerConfirm = String(localized: "snooze.picker.confirm", defaultValue: "Pause schedule")

    static let doneTitle = String(localized: "snooze.done.title", defaultValue: "Enjoy your break")
    static func doneUntil(_ date: String) -> String {
        String(localized: "snooze.done.until", defaultValue: "This schedule turns back on by itself on \(date).")
    }
    static let doneForever = String(localized: "snooze.done.forever", defaultValue: "This schedule stays paused until you turn it back on.")
    static let ok = String(localized: "snooze.ok", defaultValue: "OK")

    static func snoozedUntil(_ date: String) -> String {
        String(localized: "snooze.row.until", defaultValue: "Paused until \(date)")
    }
    static let snoozedForever = String(localized: "snooze.row.forever", defaultValue: "Paused until you turn it back on")
    static let unsnooze = String(localized: "snooze.row.unsnooze", defaultValue: "Turn back on")
    static let snoozeAction = String(localized: "snooze.row.snooze", defaultValue: "Pause")

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }

    static func line(_ snooze: ScheduleSnooze) -> String {
        switch snooze {
        case .forever: return snoozedForever
        case let .until(end): return snoozedUntil(date(end))
        }
    }
}

public struct SnoozedBlockLine: View {
    let snooze: ScheduleSnooze
    let unsnooze: () -> Void

    public init(snooze: ScheduleSnooze, unsnooze: @escaping () -> Void) {
        self.snooze = snooze
        self.unsnooze = unsnooze
    }

    public var body: some View {
        HStack(spacing: 8) {
            Label(SnoozeText.line(snooze), icon: "moon.zzz.fill")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 4)
            Button(SnoozeText.unsnooze, action: unsnooze)
                .font(.caption.weight(.semibold))
                .secondaryButtonStyle()
                .controlSize(.small)
        }
    }
}

public struct SnoozeActionLabel: View {
    public init() {}

    public var body: some View {
        Label(SnoozeText.snoozeAction, icon: "moon.zzz")
    }
}

struct SnoozeDurationPicker: View {
    @Bindable var flow: ScheduleSnoozeFlow

    var body: some View {
        TallStep {
            choice
                .padding([.horizontal, .top], 24)
        } footer: {
            VStack(spacing: 16) {
                Button { flow.confirm() } label: { Text(SnoozeText.pickerConfirm).frame(maxWidth: .infinity) }
                    .prominentButtonStyle()
                Button(SnoozeText.cancel) { flow.cancelPicker() }
                    .secondaryButtonStyle()
            }
            .padding(.top, 16)
            .padding([.horizontal, .bottom], 24)
        }
        .presentationDetents([.medium, .large])
    }

    private var choice: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                AppIcon.image("moon.zzz.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.tint)
                Text(SnoozeText.pickerTitle)
                    .font(.title3.weight(.bold))
                Text(SnoozeText.pickerDetail)
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Picker(SnoozeText.pickerTitle, selection: $flow.duration) {
                ForEach(SnoozeDuration.dayChoices, id: \.self) { count in
                    Text(SnoozeText.days(count)).tag(SnoozeDuration.days(count))
                }
                Text(SnoozeText.pickerForever).tag(SnoozeDuration.forever)
            }
            .pickerStyle(.wheel)
            .frame(maxHeight: 160)
            .onChange(of: flow.duration) { Haptic.selection() }
        }
    }
}

extension View {
    public func scheduleSnoozeFlow(_ flow: ScheduleSnoozeFlow) -> some View {
        modifier(ScheduleSnoozeModifier(flow: flow))
    }
}

struct ScheduleSnoozeModifier: ViewModifier {
    @Bindable var flow: ScheduleSnoozeFlow

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                SnoozeText.offerTitle,
                isPresented: Binding(get: { flow.deletionOffer != nil }, set: { if !$0 { flow.cancelOffer() } }),
                titleVisibility: .visible
            ) {
                Button(SnoozeText.offerSnooze) { flow.chooseSnooze() }
                Button(SnoozeText.offerDelete, role: .destructive) { flow.deleteAnyway() }
                Button(SnoozeText.cancel, role: .cancel) { flow.cancelOffer() }
            } message: {
                Text(SnoozeText.offerMessage)
            }
            .sheet(isPresented: Binding(get: { flow.picking != nil }, set: { if !$0 { flow.cancelPicker() } }), onDismiss: { flow.pickerClosed() }) {
                SnoozeDurationPicker(flow: flow)
            }
            .alert(
                SnoozeText.doneTitle,
                isPresented: Binding(get: { flow.confirmed != nil }, set: { if !$0 { flow.confirmed = nil } })
            ) {
                Button(SnoozeText.ok, role: .cancel) {}
            } message: {
                Text(flow.confirmed.map(doneLine) ?? "")
            }
            .onChange(of: flow.confirmed) { _, snooze in
                if snooze != nil { Haptic.success() }
            }
    }

    private func doneLine(_ snooze: ScheduleSnooze) -> String {
        switch snooze {
        case .forever: return SnoozeText.doneForever
        case let .until(end): return SnoozeText.doneUntil(SnoozeText.date(end))
        }
    }
}
