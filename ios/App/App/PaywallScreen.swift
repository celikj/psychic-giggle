import SwiftUI
import TaskLockKit

// The native paywall cover (roadmap P2-05b): the layout of plan section 1 over
// `PaywallModel`, with the copy of plan section 3 from `PaywallText`. A full
// screen cover over the shell's root, shown by `PaywallPresenter` (P3-08:
// before that it covered the Capacitor view controller, at the web layer's
// `Shell.present('paywall', …)`).
//
// Guideline 3.1.2(c) by construction: on a plan row the offer note is smaller
// and dimmer than the price; on the purchase button the two lines are the
// same size and the same colour, so the trial and the amount billed after it
// are stated once, equally clear. The App scheme cannot build for the
// simulator, so the view itself is checked on a device; its states are tested
// in `PaywallModelTests`.

struct PaywallScreen: View {
    let model: PaywallModel
    /// The reminder's inline explanation (plan 3.3) is showing.
    @State private var reminderAskShown = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Palette.groupedPage.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if let confirmation = model.confirmation {
                        confirmed(confirmation)
                    } else {
                        offer
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 56)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                // A form's width on an iPad, centred; an iPhone is unchanged.
                .padColumn()
            }
            // Inside the top safe area, so below the status bar or the Dynamic Island. Enabled from the first frame, also while an action runs.
            if model.confirmation == nil { closeButton }
        }
        .onAppear { model.appear() }
    }

    // MARK: Chrome and header (plan 3.1)

    private var closeButton: some View {
        Button {
            model.close()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.surface))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PaywallText.text("paywall.close"))
        .padding(.trailing, 8)
        .padding(.top, 8)
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.open")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text(PaywallText.text("paywall.title"))
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            if model.isLimit {
                limits
            } else {
                if model.request.source == "first_unlock" {
                    Text(PaywallText.text("paywall.header.just_unlocked"))
                }
                // Zero, unreadable or absent shows no line. The count is approximate, so it always says "about".
                if let count = model.stoppedThisWeek {
                    Text(PaywallText.count("paywall.header.stopped_week", count))
                }
            }
            Text(PaywallText.text("paywall.tagline"))
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var limits: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(PaywallText.text("paywall.limits.title"), systemImage: "exclamationmark.shield")
                .font(.headline)
            Text(PaywallText.count("paywall.limits.tasks", PaywallLimits.freeLockingTasksPerDay))
            Text(PaywallText.text("paywall.limits.tasks.note"))
                .font(.footnote)
                .foregroundStyle(Palette.textSecondary)
            Text(PaywallText.count("paywall.limits.dailies", PaywallLimits.freeLockingDailies))
            // What going on without Premium means for the item just added: told plainly, with no countdown or pressure.
            Text(PaywallText.text("paywall.limits.loss"))
                .font(.subheadline.weight(.medium))
                .padding(.top, 4)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }

    // MARK: The offer (plan 1, items 3 to 10)

    @ViewBuilder private var offer: some View {
        switch model.plans {
        case .ready:
            timelineCard
            features
            planRows
            purchaseButton
        // The states of the body stand in for items 3 to 6.
        case .loading:
            stateText(PaywallText.text("paywall.plans.loading"))
        case .unavailable:
            unavailable
        }
        withoutLocking
        status
        restore
        terms
    }

    private func stateText(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
    }

    private var unavailable: some View {
        VStack(spacing: 12) {
            Text(PaywallText.text("paywall.plans.unavailable"))
                .font(.callout)
                .multilineTextAlignment(.center)
            // The store's own words: without them an empty paywall looks the same whatever the cause, on a device with no console.
            if let sentence = model.offeringsError, !sentence.isEmpty {
                Text(sentence)
                    .font(.caption2)
                    .foregroundStyle(Palette.textTertiary)
                    .multilineTextAlignment(.center)
            }
            if model.purchasesConfigured {
                Button(PaywallText.text("paywall.plans.try_again")) {
                    Task { await model.tryAgain() }
                }
                .secondaryButtonStyle()
                .disabled(model.busy)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: The trial timeline card (plan 3.2)

    @ViewBuilder private var timelineCard: some View {
        if let timeline = model.previewTimeline {
            VStack(alignment: .leading, spacing: 14) {
                Text(PaywallText.text("paywall.timeline.title"))
                    .font(.headline)
                timelineRow(dayLabel(timeline.dayNumber), PaywallText.text("paywall.timeline.first_day"))
                // A trial under four days has no reminder, so no reminder row and no permission ask.
                if let reminderIndex = timeline.reminderDayIndex, let remindAt = timeline.reminderAt {
                    timelineRow(dayLabel(reminderIndex + 1), reminderLine(remindAt))
                    if model.reminderPermission == .prompt {
                        if reminderAskShown {
                            reminderAsk(dayNumber: reminderIndex + 1)
                        } else {
                            Button(PaywallText.text("paywall.reminders.action")) { reminderAskShown = true }
                                .secondaryButtonStyle()
                        }
                    }
                }
                timelineRow(
                    dayLabel(timeline.totalDays),
                    PaywallText.text("paywall.timeline.cancel_before", [
                        "date": PaywallDates.date(timeline.cancelBefore),
                        "time": PaywallDates.time(timeline.cancelBefore),
                    ])
                )
                Text(PaywallText.text("paywall.timeline.then", [
                    "price": model.selected?.product.priceString ?? "",
                    "cadence": selectedCadence,
                    "date": PaywallDates.date(timeline.endsAt),
                ]))
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        }
    }

    /// "Day 5", or "Today" for the first day.
    private func dayLabel(_ day: Int) -> String {
        day == 1 ? PaywallText.text("paywall.timeline.today") : PaywallText.text("paywall.timeline.day", ["number": String(day)])
    }

    /// The reminder-day row picks its text by the permission: promised, to opt into, or off.
    private func reminderLine(_ remindAt: Double) -> String {
        let values = ["date": PaywallDates.date(remindAt)]
        switch model.reminderPermission {
        case .granted: return PaywallText.text("paywall.timeline.reminder_day.promised", values)
        case .prompt: return PaywallText.text("paywall.timeline.reminder_day.opt_in", values)
        case .denied: return PaywallText.text("paywall.timeline.reminder_day.off", values)
        }
    }

    private func timelineRow(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(width: 76, alignment: .leading)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    // MARK: The reminder's permission (plan 3.3): inline, before iOS's own dialog

    private func reminderAsk(dayNumber: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PaywallText.text("paywall.reminders.title", ["dayNumber": String(dayNumber)]))
                .font(.subheadline.weight(.semibold))
            Text(PaywallText.text("paywall.reminders.body"))
                .font(.footnote)
                .foregroundStyle(Palette.textSecondary)
            HStack {
                Button(PaywallText.text("paywall.reminders.not_now")) { reminderAskShown = false }
                Spacer()
                Button(PaywallText.text("paywall.reminders.allow")) {
                    reminderAskShown = false
                    Task { await model.askReminderPermission() }
                }
                .prominentButtonStyle()
            }
            .font(.subheadline)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.inset))
    }

    // MARK: What Premium changes (plan 3.4)

    private var features: some View {
        VStack(alignment: .leading, spacing: 14) {
            feature("checkmark.shield", PaywallText.text("paywall.feature.locking_todos"), PaywallText.text("paywall.feature.locking_todos.detail", ["count": String(PaywallLimits.freeLockingTasksPerDay)]))
            feature("clock", PaywallText.text("paywall.feature.locking_routines"), PaywallText.text("paywall.feature.locking_routines.detail", ["count": String(PaywallLimits.freeLockingDailies)]))
            feature("calendar", PaywallText.text("paywall.feature.stats"), PaywallText.text("paywall.feature.stats.detail"))
            feature("flame", PaywallText.count("paywall.feature.freezes", PaywallLimits.premiumFreezes), PaywallText.text("paywall.feature.freezes.detail", ["count": String(PaywallLimits.freeFreezes)]))
            feature("heart", PaywallText.text("paywall.feature.support"), nil)
        }
    }

    private func feature(_ symbol: String, _ text: String, _ detail: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
        }
        .font(.subheadline.weight(.medium))
    }

    // MARK: Plans (plan 1, item 5)

    private var planRows: some View {
        VStack(spacing: 12) {
            ForEach(model.packages) { package in
                planRow(package)
            }
        }
    }

    private func planRow(_ package: PaywallPackage) -> some View {
        let copy = PaywallText.offer(package, model.eligibility(for: package))
        let selected = model.selected?.identifier == package.identifier
        return Button {
            model.select(package)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(copy.planName)
                            .font(.headline)
                        if package.packageType == "ANNUAL" {
                            // The saving against twelve monthly payments, when the offering has both plans; "Best Value" otherwise.
                            Text(annualSavings.map { PaywallText.text("paywall.plan.save_percent", ["percent": String($0)]) } ?? PaywallText.text("paywall.plan.best_value"))
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                        }
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                        }
                    }
                    // Inline, not an overlay, and always smaller and dimmer than the price.
                    if let offerNote = copy.offerNote {
                        Text(offerNote)
                            .font(.footnote)
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    // The most prominent type on the row: the billed amount.
                    Text(copy.priceString)
                        .font(.title2.weight(.bold))
                    if !copy.cadence.isEmpty {
                        Text(copy.cadence)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
        // VoiceOver: one element, read in that order, with its selected state.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowLabel(copy))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// The annual plan's saving against the monthly one, from the store's own prices (nil without both plans).
    private var annualSavings: Int? {
        let packages = model.packages
        guard let annual = packages.first(where: { $0.packageType == "ANNUAL" }),
              let monthly = packages.first(where: { $0.packageType == "MONTHLY" })
        else { return nil }
        return PaywallSavings.annualPercent(annual: annual.product.price, monthly: monthly.product.price)
    }

    /// Plan name, offer note, price, cadence: the order the row is read in.
    private func rowLabel(_ copy: SubscriptionCopy.OfferCopy) -> String {
        var parts = [copy.planName]
        if let offerNote = copy.offerNote { parts.append(offerNote) }
        parts.append(copy.priceString)
        if !copy.cadence.isEmpty { parts.append(copy.cadence) }
        return parts.joined(separator: ", ")
    }

    // MARK: The purchase button (plan 1, item 6)

    private var selectedCadence: String {
        guard let package = model.selected else { return "" }
        return PaywallText.offer(package, model.eligibility(for: package)).cadence
    }

    /// Whether the selected plan's trial may be described to this Apple ID.
    private func hasTrial(_ package: PaywallPackage) -> Bool {
        if case .freeTrial = TrialTimeline.trialOffer(package.product, model.eligibility(for: package)) { return true }
        return false
    }

    /// The button's two lines. With a free trial: "Start free trial" over "Then {price} {cadence}"; without: "Subscribe" over "{price} {cadence}".
    private func purchaseLines() -> (String, String?) {
        if model.running == .purchase { return (PaywallText.text("paywall.cta.waiting"), nil) }
        guard let package = model.selected else { return (PaywallText.text("paywall.cta.subscribe"), nil) }
        let copy = PaywallText.offer(package, model.eligibility(for: package))
        let values = ["price": copy.priceString, "cadence": copy.cadence]
        let key = hasTrial(package) ? "paywall.cta.trial_price" : "paywall.cta.subscribe_price"
        var second = PaywallText.text(key, values)
        if copy.cadence.isEmpty { second = second.trimmingCharacters(in: .whitespaces) }
        return (PaywallText.text(hasTrial(package) ? "paywall.cta.trial" : "paywall.cta.subscribe"), second)
    }

    private var purchaseButton: some View {
        let lines = purchaseLines()
        return Button {
            Task { await model.purchase() }
        } label: {
            // The second line is never smaller or dimmer than the first.
            VStack(spacing: 2) {
                Text(lines.0)
                    .font(.headline)
                if let second = lines.1 {
                    Text(second)
                        .font(.headline)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .prominentButtonStyle()
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .controlSize(.large)
        .disabled(!model.canPurchase)
        .accessibilityElement(children: .combine)
    }

    // MARK: The limit's way out, status, restore (plan 1, items 7 to 9)

    @ViewBuilder private var withoutLocking: some View {
        if model.isLimit, let label = model.request.withoutLockingLabel {
            Button(label) { model.continueWithoutLocking() }
                .secondaryButtonStyle()
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .disabled(model.busy)
        }
    }

    @ViewBuilder private var status: some View {
        VStack(spacing: 10) {
            if model.running == .restore {
                Text(PaywallText.text("paywall.restoring"))
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
            }
            // The last result's notice, in place. Information or error; never an alert.
            if let notice = model.notice {
                Text(PaywallText.message(notice.message))
                    .font(.footnote)
                    .foregroundStyle(isError(notice) ? AnyShapeStyle(Palette.alert) : AnyShapeStyle(Palette.textSecondaryColor))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        // VoiceOver reads a new notice out, as the web view's polite live region did.
        .onChange(of: model.notice.map { PaywallText.message($0.message) }) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
            // A failed purchase or restore buzzes, as the other app's paywall does (P3-18).
            if let notice = model.notice, isError(notice) { Haptic.error() }
        }
    }

    private func isError(_ notice: PaywallModel.Notice) -> Bool {
        if case .error = notice { return true }
        return false
    }

    private var restore: some View {
        Button(PaywallText.text("paywall.restore")) {
            Haptic.light()
            Task { await model.restore() }
        }
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .disabled(model.busy)
    }

    // MARK: Terms (plan 1, item 10)

    private var terms: some View {
        let packages = model.packages
        return VStack(spacing: 8) {
            if packages.isEmpty {
                // The generic sentence while no package is loaded.
                Text(PaywallText.text("paywall.terms.generic"))
            } else {
                // One full-sentence disclosure per package.
                ForEach(packages) { package in
                    let copy = PaywallText.offer(package, model.eligibility(for: package))
                    Text(PaywallText.text("paywall.terms.plan", ["plan": copy.planName, "terms": copy.terms]))
                }
            }
            HStack(spacing: 24) {
                Button(PaywallText.text("paywall.privacy")) { model.onOpenURL(PaywallLinks.privacyPolicy) }
                Button(PaywallText.text("paywall.terms_of_use")) { model.onOpenURL(PaywallLinks.termsOfUse) }
            }
            .font(.caption.weight(.semibold))
            .padding(.top, 4)
        }
        .font(.caption2)
        .foregroundStyle(Palette.textSecondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    // MARK: Confirmed (plan 1 and 3.8)

    private func confirmed(_ confirmation: PaywallModel.Confirmation) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(confirmation.started == .restored ? PaywallText.text("paywall.done.restored") : PaywallText.text("paywall.done.title"))
                .font(.title.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            if let timeline = confirmation.timeline {
                Text(PaywallText.text("paywall.done.trial_until", ["date": PaywallDates.date(timeline.endsAt)]))
                reminderLines(timeline)
            }
            Button(PaywallText.text("paywall.done.continue")) { model.done() }
                .prominentButtonStyle()
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    /// The three reminder lines appear only when the trial has one.
    @ViewBuilder private func reminderLines(_ timeline: TrialTimeline.Timeline) -> some View {
        switch model.confirmationReminder {
        case .none:
            EmptyView()
        case .promised(let remindAt):
            Text(PaywallText.text("paywall.done.reminder_set", ["date": PaywallDates.date(remindAt)]))
        case .askable(let remindAt):
            if reminderAskShown {
                reminderAsk(dayNumber: (timeline.reminderDayIndex ?? 0) + 1)
            } else {
                Button(PaywallText.text("paywall.done.reminder_action", ["date": PaywallDates.date(remindAt)])) {
                    reminderAskShown = true
                }
                .secondaryButtonStyle()
            }
        case .off:
            Text(PaywallText.text("paywall.done.reminder_off", [
                "cancelDate": PaywallDates.date(timeline.cancelBefore),
                "cancelTime": PaywallDates.time(timeline.cancelBefore),
            ]))
        }
    }
}
