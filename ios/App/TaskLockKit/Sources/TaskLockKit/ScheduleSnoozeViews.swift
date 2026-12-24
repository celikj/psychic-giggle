import Observation
import SwiftUI

// A scheduled block's break (roadmap P3-20, "vacation mode"), on screen: the
// three moments the owner's other app has. Deleting a block first asks
// whether a break would do (`snooze` / `skip`, the delete going ahead); a
// break asks for how long (one to fourteen days, or until it is turned back
// on); a block on a break says until when and offers to end it (`unSnooze`).
// The rules are `ScheduleSnooze.swift`'s; the Blocks tab's model owns one
// flow and hands it its schedule writer.

/// The break's flow: which block is asked about, which is picking a length, and the line after it is set.
@MainActor
@Observable
public final class ScheduleSnoozeFlow {
    /// What a question is about.
    public enum Context: Equatable {
        /// The block's delete was tapped: a break is offered first.
        case deletion(id: String)
        /// The block's break was asked for directly.
        case snooze(id: String)
    }

    /// The question "take a break instead?" is up for this block's delete.
    public var deletionOffer: String?
    /// The length picker is up for this block.
    public var picking: String?
    /// The length the picker shows.
    public var duration = SnoozeDuration.standard
    /// The break just set, for the line that confirms it.
    public var confirmed: ScheduleSnooze?

    private let now: @Sendable () -> Date
    /// The schedules' writer (the Blocks tab's model sets it).
    @ObservationIgnored public var apply: @MainActor (BlockerRules.ScheduleAction) -> Void = { _ in }

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    /// The delete was tapped: the break is offered first.
    public func askDelete(_ id: String) {
        deletionOffer = id
    }

    /// The offer's "take a break": the picker, for the same block.
    public func chooseSnooze() {
        guard let id = deletionOffer else { return }
        deletionOffer = nil
        start(id)
    }

    /// The offer's "delete anyway" (`skip`).
    public func deleteAnyway() {
        guard let id = deletionOffer else { return }
        deletionOffer = nil
        apply(.delete(id: id))
    }

    /// The offer closed with neither.
    public func cancelOffer() {
        deletionOffer = nil
    }

    /// A break asked for directly: the picker, starting on the standard length.
    public func start(_ id: String) {
        duration = .standard
        picking = id
    }

    /// The picker's confirm: the break from now, stored, and its line.
    public func confirm() {
        guard let id = picking else { return }
        let snooze = duration.snooze(from: now())
        picking = nil
        apply(.snooze(id: id, snooze: snooze))
        confirmed = snooze
    }

    public func cancelPicker() {
        picking = nil
    }

    /// "Turn back on" (`unSnooze`): the break ends now.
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

    /// A break's end as the row and the confirmation say it: the day and the time.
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

/// The line and the button a block on a break shows in place of its switch.
public struct SnoozedBlockLine: View {
    let snooze: ScheduleSnooze
    let unsnooze: () -> Void

    public init(snooze: ScheduleSnooze, unsnooze: @escaping () -> Void) {
        self.snooze = snooze
        self.unsnooze = unsnooze
    }

    public var body: some View {
        HStack(spacing: 8) {
            Label(SnoozeText.line(snooze), systemImage: "moon.zzz.fill")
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

/// The "Pause" action a row offers for a block not on a break.
public struct SnoozeActionLabel: View {
    public init() {}

    public var body: some View {
        Label(SnoozeText.snoozeAction, systemImage: "moon.zzz")
    }
}

/// The length picker: one to fourteen days, or until it is turned back on.
struct SnoozeDurationPicker: View {
    @Bindable var flow: ScheduleSnoozeFlow

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: "moon.zzz.fill")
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
            Button { flow.confirm() } label: { Text(SnoozeText.pickerConfirm).frame(maxWidth: .infinity) }
                .prominentButtonStyle()
            Button(SnoozeText.cancel) { flow.cancelPicker() }
                .secondaryButtonStyle()
        }
        .padding(24)
        .presentationDetents([.medium, .large])
    }
}

extension View {
    /// The break's three moments over a list of blocks: the offer before a delete, the length picker, and the line after.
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
            .sheet(isPresented: Binding(get: { flow.picking != nil }, set: { if !$0 { flow.cancelPicker() } })) {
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
