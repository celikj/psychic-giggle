import SwiftUI
import TaskLockKit

// The native paywall cover, rebuilt in the structure of the reference paywall
// (roadmap P3-23): a lead page with the promise and one button; then five
// dotted pages (the plan page and four things Premium gives) over a pinned
// stack (the plan card, "Other plans", the start pill, the fine print, the
// Terms, Privacy and Restore links and the full disclosure); the "Other plans"
// sheet; the reminder step between the start pill and the App Store sheet; the
// confirmed screen. The decisions are `PaywallStructure`'s and `PaywallModel`'s
// (tested in `PaywallRulesTests` and `PaywallModelTests`); this draws them in
// the first run's house (the near-black ground, the beam from the top, one
// light pill), dark whatever the Appearance setting says.
//
// Guideline 3.1.2(c) by construction: the start pill's two lines are the same
// size and the same colour, so the trial and the amount billed after it are
// stated once, equally clear; the card's price is its largest type; the fine
// print names the length and the price; the full disclosure sentence of the
// selected plan sits under the links. No trial word shows before RevenueCat
// confirmed this Apple ID eligible. The App scheme cannot build for the
// simulator, so the view itself is checked on a device.

struct PaywallScreen: View {
    let model: PaywallModel
    @State private var page: PaywallStructure.Page = .plan
    /// The pages seen so far: each page's picture plays once, when its page first comes in.
    @State private var seen: Set<PaywallStructure.Page> = []
    @State private var sheetShown = false
    /// The confirmed screen's reminder explanation (plan 3.3) is showing.
    @State private var reminderAskShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topTrailing) {
            PaywallGround(light: groundLight)
            Group {
                if let confirmation = model.confirmation {
                    confirmed(confirmation)
                        .transition(.opacity)
                } else {
                    switch model.step {
                    case .lead:
                        lead
                            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                    case .pages:
                        pages
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    case .reminder:
                        reminderStep
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            // A form's width on an iPad, centred; an iPhone is unchanged.
            .padColumn()
            // Inside the top safe area, so below the status bar or the Dynamic Island. Enabled from the first frame, also while an action runs.
            if model.confirmation == nil { closeButton }
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.step)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.easeSeconds), reduceMotion: reduceMotion), value: model.confirmation != nil)
        .environment(\.colorScheme, .dark)
        .onAppear { model.appear() }
        .sheet(isPresented: $sheetShown) {
            otherPlansSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Palette.house)
                .environment(\.colorScheme, .dark)
        }
        .onChange(of: sheetShown) { _, shown in model.otherPlansShown(shown) }
        // The sheet's start pill can lead to the reminder step, which is drawn on the cover under it.
        .onChange(of: model.step) { _, step in if step != .pages { sheetShown = false } }
        .onChange(of: model.confirmation != nil) { _, confirmed in if confirmed { sheetShown = false } }
        .onChange(of: page) { _, page in
            Haptic.selection()
            seen.insert(page)
            model.pageShown(page.rawValue)
        }
        .onChange(of: model.step) { _, step in if step == .pages { model.pageShown(page.rawValue) } }
        // VoiceOver reads a new notice out, as the web view's polite live region did.
        .onChange(of: model.notice.map { PaywallText.message($0.message) }) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
            // A failed purchase or restore buzzes, as the other app's paywall does (P3-18).
            if let notice = model.notice, isError(notice) { Haptic.error() }
        }
    }

    /// The beam takes strength as the cover goes on: a little on the lead page, more on the pages, full when Premium is in.
    private var groundLight: Double {
        if model.confirmation != nil { return 1 }
        switch model.step {
        case .lead: return 0.35
        case .pages: return 0.6
        case .reminder: return 0.8
        }
    }

    // MARK: Chrome

    private var closeButton: some View {
        Button {
            model.close()
        } label: {
            AppIcon.image("xmark")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.houseScreen.opacity(0.8))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .accessibilityLabel(PaywallText.text("paywall.close"))
        .padding(.trailing, 12)
        .padding(.top, 4)
    }

    // MARK: The lead page

    private var lead: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 56)
            LeadLock()
            Spacer(minLength: 24)
            VStack(spacing: 14) {
                Text(PaywallText.text("paywall.lead.title"))
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Palette.houseScreen)
                    .accessibilityAddTraits(.isHeader)
                Text(PaywallText.message(PaywallStructure.leadBody(source: model.request.source)))
                    .font(.body)
                    .foregroundStyle(Palette.houseScreen.opacity(0.68))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 28)
            Spacer(minLength: 32)
            VStack(spacing: 14) {
                HousePill(first: PaywallText.text("paywall.lead.cta")) {
                    model.showPages()
                }
                if let check = PaywallStructure.leadCheck(source: model.request.source, stoppedThisWeek: model.stoppedThisWeek) {
                    Label(PaywallText.message(check), icon: "checkmark")
                        .font(.footnote)
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                        .multilineTextAlignment(.center)
                } else {
                    withoutLocking
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
    }

    // MARK: The five dotted pages and the pinned stack

    private var pages: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    PageDots(page: page)
                        .padding(.top, 18)
                    pager
                        .frame(height: max(220, proxy.size.height * 0.4))
                    Spacer(minLength: 8)
                    pinned
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                }
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// The five pages, moved by the finger: a page fades and shrinks a little as it leaves, and the next one grows into place. The scroll view is taller than its pages (`Self.glowRoom`), so a picture's glow is not cut at its edge.
    private var pager: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(PaywallStructure.Page.allCases, id: \.self) { each in
                    pageContent(each)
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(.interactive, axis: .horizontal) { [reduceMotion] content, phase in
                            content
                                .opacity(reduceMotion ? 1 : 1 - abs(phase.value) * 0.7)
                                .scaleEffect(reduceMotion ? 1 : 1 - abs(phase.value) * 0.1)
                        }
                        .id(each)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, Self.glowRoom)
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(get: { page }, set: { if let shown = $0 { page = shown } }))
        .scrollIndicators(.hidden)
        .padding(.vertical, -Self.glowRoom)
        .onAppear { seen.insert(page) }
    }

    private static let glowRoom: CGFloat = 32

    private func pageContent(_ page: PaywallStructure.Page) -> some View {
        VStack(spacing: 18) {
            Text(pageTitle(page))
                .font(.title2.weight(.bold))
                .foregroundStyle(Palette.houseScreen)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 32)
                .accessibilityAddTraits(.isHeader)
            ShrinkToFit { pageVisual(page, shown: reduceMotion || seen.contains(page)) }
                .accessibilityHidden(true)
        }
        .padding(.top, 14)
    }

    /// Each page's title over two lines; the plan page's is one sentence that wraps.
    private func pageTitle(_ page: PaywallStructure.Page) -> String {
        switch page {
        case .plan:
            return PaywallText.text("paywall.page.plan.title")
        case .tasks:
            return PaywallText.text("paywall.page.tasks.title") + "\n" + PaywallText.text("paywall.page.tasks.line2")
        case .week:
            return PaywallText.text("paywall.page.week.title") + "\n" + PaywallText.text("paywall.page.week.line2")
        case .passes:
            return PaywallText.text("paywall.page.passes.title", ["passes": String(ItemRules.emergencyPassesPerDay(isPremium: true))])
                + "\n" + PaywallText.text("paywall.page.passes.line2", ["freezes": String(PaywallLimits.premiumFreezes)])
        case .shield:
            return PaywallText.text("paywall.page.shield.title") + "\n" + PaywallText.text("paywall.page.shield.line2")
        }
    }

    @ViewBuilder private func pageVisual(_ page: PaywallStructure.Page, shown: Bool) -> some View {
        switch page {
        case .plan: LockToOpenVisual(shown: shown)
        case .tasks: TaskTilesVisual(shown: shown)
        case .week: WeekBarsVisual(shown: shown)
        case .passes: PassesVisual(passes: ItemRules.emergencyPassesPerDay(isPremium: true), freezes: PaywallLimits.premiumFreezes, shown: shown)
        case .shield: ShieldThemesVisual(shown: shown)
        }
    }

    /// The card, "Other plans", the start pill, the fine print, the links and the disclosure: the same on all five pages.
    private var pinned: some View {
        VStack(spacing: 14) {
            switch model.plans {
            case .ready:
                if let headline = model.headline {
                    PlanCard(package: headline, eligibility: model.eligibility(for: headline))
                        .animation(Motion.adjusted(.easeInOut(duration: Motion.easeSeconds), reduceMotion: reduceMotion), value: model.eligibility(for: headline))
                }
                if !model.otherPackages.isEmpty {
                    otherPlansPill
                }
            case .loading:
                stateText(PaywallText.text("paywall.plans.loading"))
            case .unavailable:
                unavailable
            }
            startPill
            finePrintOrNotice
            links
            withoutLocking
            disclosure
        }
    }

    private func stateText(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Palette.houseScreen.opacity(0.68))
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(Palette.houseRaised.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var unavailable: some View {
        VStack(spacing: 12) {
            Text(PaywallText.text("paywall.plans.unavailable"))
                .font(.callout)
                .foregroundStyle(Palette.houseScreen)
                .multilineTextAlignment(.center)
            // The store's own words: without them an empty paywall looks the same whatever the cause, on a device with no console.
            if let sentence = model.offeringsError, !sentence.isEmpty {
                Text(sentence)
                    .font(.caption2)
                    .foregroundStyle(Palette.houseScreen.opacity(0.5))
                    .multilineTextAlignment(.center)
            }
            if model.purchasesConfigured {
                Button {
                    Task { await model.tryAgain() }
                } label: {
                    Text(PaywallText.text("paywall.plans.try_again"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 40)
                        .background(Palette.houseRaised, in: Capsule())
                }
                .buttonStyle(.plain)
                .buttonHaptic()
                .disabled(model.busy)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Palette.houseRaised.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var otherPlansPill: some View {
        Button {
            sheetShown = true
        } label: {
            HStack(spacing: 6) {
                Text(PaywallText.text("paywall.other_plans"))
                    .font(.subheadline.weight(.semibold))
                AppIcon.image("chevron.down")
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Palette.houseScreen)
            .padding(.horizontal, 20)
            .frame(minHeight: 40)
            .background(Palette.house, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.houseScreen.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .disabled(model.busy)
    }

    // MARK: The start pill, the fine print, the links

    /// The pill's two lines for the selected plan, resolved; an empty cadence leaves no trailing space.
    private var startLines: (first: String, second: String?) {
        let package = model.selected
        let copy = package.map { PaywallText.offer($0, model.eligibility(for: $0)) }
        let trial = package.map { PaywallStructure.hasTrial($0.product, model.eligibility(for: $0)) } ?? false
        let lines = PaywallStructure.startLines(copy, trial: trial, purchasing: model.running == .purchase)
        return (PaywallText.message(lines.first), lines.second.map { PaywallText.message($0).trimmingCharacters(in: .whitespaces) })
    }

    private var startPill: some View {
        let lines = startLines
        return HousePill(first: lines.first, second: lines.second, disabled: !model.canPurchase) {
            Task { await model.start() }
        }
    }

    private var finePrintOrNotice: some View {
        Group {
            // The last result's notice takes the fine print's place while it shows: information or error, never an alert.
            if let notice = model.notice {
                Text(PaywallText.message(notice.message))
                    .foregroundStyle(isError(notice) ? AnyShapeStyle(Palette.alert) : AnyShapeStyle(Palette.houseScreen.opacity(0.7)))
            } else if model.running == .restore {
                Text(PaywallText.text("paywall.restoring"))
                    .foregroundStyle(Palette.houseScreen.opacity(0.7))
            } else {
                Text(PaywallText.message(finePrint))
                    .foregroundStyle(Palette.houseScreen.opacity(0.7))
            }
        }
        .font(.footnote)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    private var finePrint: PaywallMessage {
        guard let package = model.selected else { return PaywallMessage("paywall.fine.renews") }
        let eligibility = model.eligibility(for: package)
        return PaywallStructure.finePrint(PaywallText.offer(package, eligibility), trialDays: PaywallStructure.trialDays(package.product, eligibility))
    }

    private func isError(_ notice: PaywallModel.Notice) -> Bool {
        if case .error = notice { return true }
        return false
    }

    /// Short labels on the screen; VoiceOver reads the full names.
    private var links: some View {
        HStack(spacing: 28) {
            linkButton("paywall.link.terms", accessibility: "paywall.terms_of_use") { model.onOpenURL(PaywallLinks.termsOfUse) }
            linkButton("paywall.link.privacy", accessibility: "paywall.privacy") { model.onOpenURL(PaywallLinks.privacyPolicy) }
            linkButton("paywall.link.restore", accessibility: "paywall.restore") {
                Haptic.light()
                Task { await model.restore() }
            }
            .disabled(model.busy)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(Palette.houseScreen.opacity(0.55))
    }

    private func linkButton(_ key: String, accessibility: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(PaywallText.text(key))
                .frame(minHeight: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PaywallText.text(accessibility))
    }

    /// The limit's way out, as a text button.
    @ViewBuilder private var withoutLocking: some View {
        if model.isLimit, let label = model.request.withoutLockingLabel {
            Button {
                model.continueWithoutLocking()
            } label: {
                Text(label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.houseScreen.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 36)
            }
            .buttonStyle(.plain)
            .buttonHaptic()
            .disabled(model.busy)
        }
    }

    /// The selected plan's full-sentence disclosure: the one the pill buys. The generic sentence while no plan is loaded.
    private var disclosure: some View {
        Text(disclosureText)
            .font(.caption2)
            .foregroundStyle(Palette.houseScreen.opacity(0.45))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var disclosureText: String {
        guard let package = model.selected else { return PaywallText.text("paywall.terms.generic") }
        let copy = PaywallText.offer(package, model.eligibility(for: package))
        return PaywallText.text("paywall.terms.plan", ["plan": copy.planName, "terms": copy.terms])
    }

    // MARK: The "Other plans" sheet

    private var otherPlansSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(PaywallText.text("paywall.other_plans"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Palette.houseScreen)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    sheetShown = false
                } label: {
                    AppIcon.image("xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .buttonHaptic()
                .accessibilityLabel(PaywallText.text("paywall.close"))
            }
            .padding(.top, 18)
            ScrollView {
                VStack(spacing: 18) {
                    ForEach(model.otherPackages) { package in
                        sheetRow(package)
                    }
                }
                .padding(.top, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            startPill
            finePrintOrNotice
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
    }

    private func sheetRow(_ package: PaywallPackage) -> some View {
        let eligibility = model.eligibility(for: package)
        let copy = PaywallText.offer(package, eligibility)
        let row = PaywallStructure.sheetRow(package.product, copy, eligibility)
        let selected = model.selected?.identifier == package.identifier
        let title = PaywallText.message(row.title)
        let detail = row.detail.map { PaywallText.message($0) }
        let perDay = row.perDay.map { PaywallText.message($0) }
        let badge = row.badge.map { PaywallText.message($0) }
        return Button {
            model.select(package)
            Haptic.selection()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Palette.houseScreen.opacity(0.6))
                    }
                }
                Spacer(minLength: 8)
                if let perDay {
                    Text(perDay)
                        .font(.footnote)
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Palette.accent : Palette.houseScreen.opacity(0.1), lineWidth: selected ? 2 : 1)
            )
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.house)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Palette.accent, in: Capsule())
                        .offset(x: -14, y: -10)
                }
            }
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .disabled(model.busy)
        // VoiceOver: one element, read in that order, with its selected state.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, detail, perDay, badge].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
    }

    // MARK: The reminder step

    @ViewBuilder private var reminderStep: some View {
        if let package = model.selected, let timeline = model.reminderStepTimeline, let remindAt = timeline.reminderAt {
            ReminderStepView(
                content: TrialReminderContent.make(timeline: timeline, premiumName: PaywallText.premiumName, product: package.product, resolve: { PaywallText.message($0) }),
                remindAt: remindAt,
                choices: model.reminderChoices.map { ReminderStepView.Choice(daysBefore: $0.daysBefore, remindAt: $0.remindAt) },
                lead: PaywallStructure.daysBefore(timeline) ?? model.reminderLead,
                permission: model.reminderPermission,
                busy: model.busy,
                onChoose: { days in
                    Haptic.selection()
                    model.chooseReminderLead(days)
                }
            ) {
                Task { await model.continueFromReminder() }
            }
        }
    }

    // MARK: Confirmed (plan 1 and 3.8)

    private func confirmed(_ confirmation: PaywallModel.Confirmation) -> some View {
        VStack(spacing: 16) {
            Spacer(minLength: 40)
            LeadLock(opened: true)
            Text(confirmation.started == .restored ? PaywallText.text("paywall.done.restored") : PaywallText.text("paywall.done.title"))
                .font(.title.weight(.bold))
                .foregroundStyle(Palette.houseScreen)
                .accessibilityAddTraits(.isHeader)
            if let timeline = confirmation.timeline {
                Text(PaywallText.text("paywall.done.trial_until", ["date": PaywallDates.date(timeline.endsAt)]))
                    .foregroundStyle(Palette.houseScreen.opacity(0.75))
                reminderLines(timeline)
            }
            Spacer(minLength: 24)
            HousePill(first: PaywallText.text("paywall.done.continue")) { model.done() }
                .padding(.bottom, 12)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .onAppear { Haptic.success() }
    }

    /// The three reminder lines appear only when the trial has one.
    @ViewBuilder private func reminderLines(_ timeline: TrialTimeline.Timeline) -> some View {
        switch model.confirmationReminder {
        case .none:
            EmptyView()
        case .promised(let remindAt):
            Text(PaywallText.text("paywall.done.reminder_set", ["date": PaywallDates.date(remindAt)]))
                .foregroundStyle(Palette.houseScreen.opacity(0.75))
        case .askable(let remindAt):
            if reminderAskShown {
                reminderAsk(dayNumber: (timeline.reminderDayIndex ?? 0) + 1)
            } else {
                Button {
                    reminderAskShown = true
                } label: {
                    Text(PaywallText.text("paywall.done.reminder_action", ["date": PaywallDates.date(remindAt)]))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(Palette.houseRaised, in: Capsule())
                }
                .buttonStyle(.plain)
                .buttonHaptic()
            }
        case .off:
            Text(PaywallText.text("paywall.done.reminder_off", [
                "cancelDate": PaywallDates.date(timeline.cancelBefore),
                "cancelTime": PaywallDates.time(timeline.cancelBefore),
            ]))
            .foregroundStyle(Palette.houseScreen.opacity(0.75))
        }
    }

    /// The reminder's permission (plan 3.3): inline, before iOS's own dialog.
    private func reminderAsk(dayNumber: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PaywallText.text("paywall.reminders.title", ["dayNumber": String(dayNumber)]))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.houseScreen)
            Text(PaywallText.text("paywall.reminders.body"))
                .font(.footnote)
                .foregroundStyle(Palette.houseScreen.opacity(0.65))
            HStack {
                Button {
                    reminderAskShown = false
                } label: {
                    Text(PaywallText.text("paywall.reminders.not_now"))
                        .foregroundStyle(Palette.houseScreen.opacity(0.7))
                        .frame(minHeight: 36)
                }
                Spacer()
                Button {
                    reminderAskShown = false
                    Task { await model.askReminderPermission() }
                } label: {
                    Text(PaywallText.text("paywall.reminders.allow"))
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.house)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 36)
                        .background(Palette.houseScreen, in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .font(.subheadline)
        }
        .multilineTextAlignment(.leading)
        .padding(14)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - The parts

/// The first run's ground: the house, and a warm beam from the top edge that takes strength as `light` grows.
private struct PaywallGround: View {
    let light: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Palette.house
                beam(proxy.size, topHalf: 0.04, footHalf: 0.62, strength: 0.3)
                beam(proxy.size, topHalf: 0.015, footHalf: 0.2, strength: 0.2)
            }
        }
        .ignoresSafeArea()
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: light)
        .accessibilityHidden(true)
    }

    private func beam(_ size: CGSize, topHalf: CGFloat, footHalf: CGFloat, strength: Double) -> some View {
        Path { path in
            path.move(to: CGPoint(x: size.width * (0.5 - topHalf), y: -24))
            path.addLine(to: CGPoint(x: size.width * (0.5 + topHalf), y: -24))
            path.addLine(to: CGPoint(x: size.width * (0.5 + footHalf), y: size.height * 0.8))
            path.addLine(to: CGPoint(x: size.width * (0.5 - footHalf), y: size.height * 0.8))
            path.closeSubpath()
        }
        .fill(LinearGradient(
            colors: [Palette.glow.opacity(strength * (0.5 + 0.5 * light)), Palette.glow.opacity(strength * 0.3), .clear],
            startPoint: .top,
            endPoint: .bottom
        ))
        .blur(radius: 18)
    }
}

/// The plain style without its dimming of a disabled button, which would fade the pill's own disabled colours past reading.
private struct UndimmedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The one button of a screen: a pill of the house's off-white with near-black text, the full width. Two lines are the same size and the same colour (3.1.2(c)).
private struct HousePill: View {
    let first: String
    var second: String? = nil
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(first)
                if let second {
                    Text(second)
                }
            }
            .font(.headline)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 58)
            // Not to be tapped now: off-white text on the raised ground, so it still reads.
            .foregroundStyle(disabled ? Palette.houseScreen.opacity(0.7) : Palette.house)
            .background(disabled ? Palette.houseRaised : Palette.houseScreen, in: Capsule())
        }
        .buttonStyle(UndimmedButtonStyle())
        .buttonHaptic()
        .disabled(disabled)
        // Read as one: both lines.
        .accessibilityElement(children: .combine)
    }
}

/// The five dots over the pages; the current one is the house's off-white.
private struct PageDots: View {
    let page: PaywallStructure.Page

    var body: some View {
        HStack(spacing: 8) {
            ForEach(PaywallStructure.Page.allCases, id: \.self) { each in
                Circle()
                    .fill(Palette.houseScreen.opacity(each == page ? 1 : 0.28))
                    .frame(width: 7, height: 7)
            }
        }
        .animation(.easeOut(duration: Motion.quickSeconds), value: page)
        .accessibilityHidden(true)
    }
}

/// The selected tick: an off-white disc with a near-black check.
private struct CheckDot: View {
    var body: some View {
        AppIcon.image("checkmark")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Palette.house)
            .frame(width: 26, height: 26)
            .background(Palette.houseScreen, in: Circle())
            .accessibilityHidden(true)
    }
}

/// The plan card: the plan's name with its per-day line, the full price on the right in the card's largest type, and, only for a confirmed trial, the trial row.
private struct PlanCard: View {
    let package: PaywallPackage
    let eligibility: IntroOfferEligibility?

    var body: some View {
        let copy = PaywallText.offer(package, eligibility)
        let perDay = PaywallStructure.perDayLine(package.product).map { PaywallText.message($0) }
        let trial = PaywallStructure.trialRow(package.product, eligibility)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy.planName)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Palette.houseScreen)
                    if let perDay {
                        Text(perDay)
                            .font(.footnote)
                            .foregroundStyle(Palette.houseScreen.opacity(0.6))
                    }
                }
                Spacer(minLength: 8)
                Text(copy.priceString)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Palette.houseScreen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .combine)
            if let trial {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(PaywallText.message(trial.title))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Palette.houseScreen)
                        Text(PaywallText.message(trial.detail))
                            .font(.footnote)
                            .foregroundStyle(Palette.houseScreen.opacity(0.6))
                    }
                    Spacer()
                    CheckDot()
                }
                .padding(14)
                .background(Palette.house.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.1), lineWidth: 1))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isSelected)
                .transition(.opacity)
            }
        }
        .padding(20)
        .background(
            ZStack {
                Palette.houseRaised
                RadialGradient(colors: [Palette.glow.opacity(0.18), .clear], center: .topTrailing, startRadius: 4, endRadius: 220)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        )
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.12), lineWidth: 1))
    }
}

/// The lead page's centrepiece: the padlock in the beam, shut, which opens a moment after the page appears (at once with Reduce Motion). `opened` draws it open from the start, for the confirmed screen.
private struct LeadLock: View {
    var opened = false
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AppIcon.image(open || opened ? "lock.open.fill" : "lock.fill")
            .font(.system(size: 84, weight: .regular))
            .foregroundStyle(Palette.accent)
            .contentTransition(.symbolEffect(.replace))
            .shadow(color: Palette.glow.opacity(0.7), radius: 28)
            .frame(width: 150, height: 150)
            .background(Circle().fill(Palette.glow.opacity(0.14)).blur(radius: 30))
            .accessibilityHidden(true)
            .task {
                guard !opened, !open else { return }
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(900)) }
                open = true
                Haptic.light()
            }
    }
}

/// A picture at its own size, made smaller when its page has less room (a small iPhone, a long title), so it never pushes the title away or loses an edge.
private struct ShrinkToFit<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var natural: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            content
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { own in
                        Color.clear
                            .onAppear { natural = own.size.height }
                            .onChange(of: own.size.height) { _, height in natural = height }
                    }
                }
                .scaleEffect(natural > proxy.size.height && natural > 0 ? proxy.size.height / natural : 1)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// The plan page: a locked tile turning into an open one, each with its callout. The second lock opens when the page comes in.
private struct LockToOpenVisual: View {
    let shown: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            tile(symbol: "lock.fill", callout: PaywallText.text("paywall.page.plan.locked"), lit: false)
            AppIcon.image("arrow.right")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.houseScreen.opacity(0.5))
                .padding(.bottom, 34)
                .offset(x: shown ? 0 : -14)
                .opacity(shown ? 1 : 0)
                .animation(.spring(duration: 0.5, bounce: 0.2).delay(0.15), value: shown)
            tile(symbol: shown ? "lock.open.fill" : "lock.fill", callout: PaywallText.text("paywall.page.plan.open"), lit: true)
        }
        .padding(.horizontal, 20)
    }

    private func tile(symbol: String, callout: String, lit: Bool) -> some View {
        VStack(spacing: 12) {
            Text(callout)
                .font(.caption.weight(.semibold))
                .foregroundStyle(lit ? Palette.house : Palette.houseScreen)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(lit ? Palette.accent : Palette.houseRaised, in: Capsule())
                .fixedSize(horizontal: false, vertical: true)
            AppIcon.image(symbol)
                .font(.system(size: 38))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(lit ? Palette.accent : Palette.houseScreen.opacity(0.55))
                .frame(width: 96, height: 96)
                .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: lit ? Palette.glow.opacity(shown ? 0.6 : 0) : .clear, radius: 20)
                .animation(.easeInOut(duration: 0.5).delay(0.35), value: shown)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Benefit 1: task tiles, each with a lock badge, running off the edge.
private struct TaskTilesVisual: View {
    let shown: Bool

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<6, id: \.self) { index in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Circle()
                            .strokeBorder(Palette.houseScreen.opacity(0.5), lineWidth: 1.5)
                            .frame(width: 18, height: 18)
                        Spacer()
                        AppIcon.image("lock.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.house)
                            .frame(width: 24, height: 24)
                            .background(Palette.accent, in: Circle())
                    }
                    Capsule().fill(Palette.houseScreen.opacity(0.35)).frame(width: 70 - CGFloat(index % 3) * 12, height: 8)
                    Capsule().fill(Palette.houseScreen.opacity(0.18)).frame(width: 52, height: 6)
                }
                .padding(14)
                .frame(width: 118, height: 104)
                .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .offset(x: shown ? 0 : 60, y: index.isMultiple(of: 2) ? -10 : 10)
                .opacity(shown ? 1 : 0.3)
                .animation(.spring(duration: 0.6, bounce: 0.2).delay(Double(index) * 0.05), value: shown)
            }
        }
        // Room for the tiles' steps up and down, so the clip takes only the sides.
        .padding(.vertical, 12)
        .fixedSize()
        // `minWidth: 0`: without it the frame grows to the six tiles and they show over the page before.
        .frame(minWidth: 0, maxWidth: .infinity)
        // Fades out at the sides, which also clips it: mid-swipe the page's edge is on the screen, and a hard cut through a tile shows.
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }
}

/// Benefit 2: seven bars over the week's day letters, no numbers.
private struct WeekBarsVisual: View {
    let shown: Bool
    private let heights: [CGFloat] = [0.45, 0.7, 0.55, 0.9, 0.65, 1, 0.8]

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(0..<7, id: \.self) { index in
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.accent, Palette.glow.opacity(0.5)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 24, height: 130 * heights[index])
                        .scaleEffect(y: shown ? 1 : 0.15, anchor: .bottom)
                        .animation(.spring(duration: 0.6, bounce: 0.25).delay(Double(index) * 0.05), value: shown)
                        .shadow(color: index == 5 ? Palette.glow.opacity(0.6) : .clear, radius: 14)
                    Text(letter(index))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                }
            }
        }
        .padding(20)
        .background(Palette.houseRaised.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// The week's day letters in the device's language, from its first weekday.
    private func letter(_ index: Int) -> String {
        let letters = Calendar.current.veryShortStandaloneWeekdaySymbols
        guard !letters.isEmpty else { return "" }
        return letters[(Calendar.current.firstWeekday - 1 + index) % letters.count]
    }
}

/// Benefit 3: the day's passes and the month's freezes around a streak flame.
private struct PassesVisual: View {
    let passes: Int
    let freezes: Int
    let shown: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Palette.houseScreen.opacity(0.1), lineWidth: 1)
                .frame(width: 210, height: 210)
            AppIcon.image("flame.fill")
                .font(.system(size: 64))
                .foregroundStyle(Palette.accent)
                .shadow(color: Palette.glow.opacity(0.7), radius: 24)
            ForEach(0..<(passes + freezes), id: \.self) { index in
                token(index)
                    .scaleEffect(shown ? 1 : 0.4)
                    .offset(shown ? offset(index) : .zero)
                    .opacity(shown ? 1 : 0)
                    .animation(.spring(duration: 0.6, bounce: 0.25).delay(Double(index) * 0.06), value: shown)
            }
        }
        .frame(width: 260, height: 260)
    }

    private func token(_ index: Int) -> some View {
        let pass = index < passes
        return AppIcon.image(pass ? "ticket.fill" : "snowflake")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(pass ? Palette.house : Palette.houseScreen)
            .frame(width: 46, height: 46)
            .background(pass ? Palette.accent : Palette.houseRaised, in: Circle())
    }

    /// Evenly round the ring, the first at the top.
    private func offset(_ index: Int) -> CGSize {
        let total = Double(max(passes + freezes, 1))
        let radians = (Double(index) / total * 360 - 90) * .pi / 180
        return CGSize(width: cos(radians) * 105, height: sin(radians) * 105)
    }
}

/// Benefit 4: two block screens in two of the block screen's own themes, each with a message line.
private struct ShieldThemesVisual: View {
    let shown: Bool

    private var themes: [ShieldSettingsRules.Theme] {
        ShieldSettingsRules.themes.filter { $0.id == "ocean" || $0.id == "dusk" }
    }

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Array(themes.enumerated()), id: \.element.id) { index, theme in
                screen(theme)
                    .rotationEffect(.degrees(shown ? (index == 0 ? -6 : 6) : 0))
                    .offset(x: shown ? 0 : (index == 0 ? 40 : -40))
                    .animation(.spring(duration: 0.6, bounce: 0.25), value: shown)
            }
        }
        // Room for the turned corners.
        .padding(.vertical, 8)
    }

    private func screen(_ theme: ShieldSettingsRules.Theme) -> some View {
        let accent = color(theme.accent)
        return VStack(spacing: 12) {
            AppIcon.image("lock.shield.fill")
                .font(.system(size: 34))
                .foregroundStyle(accent)
            Capsule().fill(Palette.houseScreen.opacity(0.7)).frame(width: 74, height: 8)
            Capsule().fill(Palette.houseScreen.opacity(0.35)).frame(width: 56, height: 6)
            Capsule().fill(accent).frame(width: 84, height: 26)
                .padding(.top, 8)
        }
        .frame(width: 128, height: 196)
        .background(color(theme.background), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(accent.opacity(0.4), lineWidth: 1))
        .shadow(color: accent.opacity(0.35), radius: 18)
    }

    /// `#RRGGBB` of a theme; the house's off-white for anything else.
    private func color(_ hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return Palette.houseScreen }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

/// The reminder step: the question, a lock screen on the chosen reminder's day and hour with the reminder itself, a row per lead the trial has room for (two or three days before the charge; three, D17's day 5, until another is picked), Continue and the line about notifications.
private struct ReminderStepView: View {
    struct Choice: Identifiable {
        let daysBefore: Int
        let remindAt: Double
        var id: Int { daysBefore }
    }

    let content: TrialReminderContent
    let remindAt: Double
    let choices: [Choice]
    let lead: Int
    let permission: TrialReminder.Permission
    let busy: Bool
    let onChoose: (Int) -> Void
    let onContinue: () -> Void

    private var date: Date { Date(timeIntervalSince1970: remindAt / 1000) }

    var body: some View {
        VStack(spacing: 0) {
            Text(PaywallText.text("paywall.reminder_step.title"))
                .font(.title2.weight(.bold))
                .foregroundStyle(Palette.houseScreen)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 32)
                .padding(.top, 60)
                .accessibilityAddTraits(.isHeader)
            mockup
                .frame(maxHeight: .infinity)
                .padding(.vertical, 12)
            VStack(spacing: 14) {
                choiceCard
                HousePill(first: PaywallText.text("paywall.reminder_step.continue"), disabled: busy, action: onContinue)
                Text(PaywallText.text(permission == .granted ? "paywall.reminder_step.granted" : "paywall.reminder_step.ask"))
                    .font(.footnote)
                    .foregroundStyle(Palette.houseScreen.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }

    private var mockup: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(LinearGradient(colors: [Palette.glow.opacity(0.22), Palette.house], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 46, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.22), lineWidth: 5))
                .frame(width: 250)
                .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
            VStack(spacing: 2) {
                Capsule().fill(Palette.house).frame(width: 72, height: 22)
                    .padding(.top, 12)
                    .padding(.bottom, 14)
                Text(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.houseScreen.opacity(0.75))
                Text(date.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.houseScreen.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 210)
                banner
                    .padding(.top, 18)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.title + ". " + content.body)
    }

    private var banner: some View {
        HStack(alignment: .top, spacing: 10) {
            AppIcon.image("lock.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Palette.house)
                .frame(width: 34, height: 34)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(content.title)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(PaywallText.text("paywall.reminder_step.now"))
                        .font(.caption2)
                        .foregroundStyle(Palette.houseScreen.opacity(0.5))
                }
                Text(content.body)
                    .font(.caption)
                    .lineLimit(3)
                    .foregroundStyle(Palette.houseScreen.opacity(0.8))
            }
            .foregroundStyle(Palette.houseScreen)
        }
        .padding(12)
        .frame(maxWidth: 310)
        .background(Palette.houseRaised.opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.1), lineWidth: 1))
        .padding(.horizontal, 20)
    }

    /// One card, a row per lead with a divider between, the chosen one ticked.
    private var choiceCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                if index > 0 {
                    Rectangle().fill(Palette.houseScreen.opacity(0.1)).frame(height: 1).padding(.horizontal, 18)
                }
                row(choice)
            }
        }
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.1), lineWidth: 1))
    }

    private func row(_ choice: Choice) -> some View {
        let chosen = choice.daysBefore == lead
        let title = PaywallText.count("paywall.reminder_step.before", choice.daysBefore)
        let day = Date(timeIntervalSince1970: choice.remindAt / 1000).formatted(.dateTime.month(.wide).day())
        return Button {
            onChoose(choice.daysBefore)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen)
                    Text(day)
                        .font(.subheadline)
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                }
                Spacer()
                if chosen {
                    CheckDot()
                } else {
                    Circle()
                        .strokeBorder(Palette.houseScreen.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 26, height: 26)
                        .accessibilityHidden(true)
                }
            }
            .padding(18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .disabled(busy)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + ", " + day)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : [.isButton])
    }
}
