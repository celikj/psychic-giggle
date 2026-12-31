import SwiftUI
import TaskLockKit

struct PaywallScreen: View {
    let model: PaywallModel
    @State private var page: PaywallStructure.Page = .plan
    @State private var seen: Set<PaywallStructure.Page> = []
    @State private var sheetShown = false
    @State private var reminderAskShown = false
    @State private var dataShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Palette.house.ignoresSafeArea()
            Group {
                if let confirmation = model.confirmation {
                    confirmed(confirmation)
                        .transition(.opacity.orFadeIn(reduceMotion))
                } else {
                    switch model.step {
                    case .lead:
                        lead
                            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)).orFadeIn(reduceMotion))
                    case .pages:
                        pages
                            .transition(.move(edge: .trailing).combined(with: .opacity).orFadeIn(reduceMotion))
                    case .reminder:
                        reminderStep
                            .transition(.move(edge: .bottom).combined(with: .opacity).orFadeIn(reduceMotion))
                    }
                }
            }
            .padColumn()
            if model.confirmation == nil {
                if model.request.required { backButton } else { closeButton }
            }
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
        .sheet(isPresented: $dataShown) {
            SavedDataScreen(appName: AppBrand.displayName, version: AppVersion.current, gate: AccessGate.shared) {
                UIApplication.shared.open(PaywallLinks.manageSubscriptions)
            }
            .environment(\.colorScheme, .dark)
        }
        .onChange(of: sheetShown) { _, shown in model.otherPlansShown(shown) }
        .onChange(of: model.step) { _, step in if step != .pages { sheetShown = false } }
        .onChange(of: model.confirmation != nil) { _, confirmed in
            guard confirmed else { return }
            sheetShown = false
            dataShown = false
        }
        .onChange(of: page) { _, page in
            Haptic.selection()
            seen.insert(page)
            model.pageShown(page.rawValue)
        }
        .onChange(of: model.step) { _, step in if step == .pages { model.pageShown(page.rawValue) } }
        .onChange(of: model.notice.map { PaywallText.message($0.message) }) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
            if let notice = model.notice, isError(notice) { Haptic.error() }
        }
    }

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

    @ViewBuilder private var backButton: some View {
        if model.step != .lead {
            Button {
                model.stepBack()
            } label: {
                AppIcon.image("chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Palette.houseScreen.opacity(0.8))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .buttonHaptic()
            .accessibilityLabel(PaywallText.text("paywall.required.back"))
            .disabled(model.busy)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)
            .padding(.top, 4)
        }
    }

    @ViewBuilder private var requiredActions: some View {
        if model.request.required {
            if model.mayContinue {
                VStack(spacing: 2) {
                    Button {
                        model.continueForNow()
                    } label: {
                        Text(PaywallText.text("paywall.required.continue"))
                            .font(.body.weight(.medium))
                            .foregroundStyle(Palette.houseScreen)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .buttonHaptic()
                    Text(PaywallText.text("paywall.required.continue.detail"))
                        .font(.footnote)
                        .foregroundStyle(Palette.houseScreen.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                dataShown = true
            } label: {
                Text(PaywallText.text("paywall.required.data"))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Palette.houseScreen.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .buttonHaptic()
            .disabled(model.busy)
        }
    }

    private var leadBeats: [PaywallStructure.LeadBeat] {
        guard let package = model.headline else { return [] }
        let eligibility = model.eligibility(for: package)
        return PaywallStructure.leadBeats(
            package.product,
            PaywallText.offer(package, eligibility),
            eligibility,
            reminderDaysBefore: model.reminderStepTimeline.flatMap(PaywallStructure.daysBefore)
        )
    }

    private var leadBody: PaywallMessage {
        if model.request.required { return model.requiredBody }
        guard let package = model.headline, let days = PaywallStructure.trialDays(package.product, model.eligibility(for: package)) else {
            return PaywallStructure.leadBody(source: model.request.source)
        }
        return PaywallStructure.trialLeadBody(source: model.request.source, stoppedThisWeek: model.stoppedThisWeek, trialDays: days)
    }

    private var lead: some View {
        let beats = leadBeats
        let offersTrial = !beats.isEmpty
        return GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: offersTrial ? 36 : 56)
                    LeadLock(compact: offersTrial)
                    Spacer(minLength: offersTrial ? 8 : 24)
                    VStack(spacing: offersTrial ? 10 : 14) {
                        Text(PaywallText.text("paywall.lead.title"))
                            .font(offersTrial ? .title.weight(.bold) : .largeTitle.weight(.bold))
                            .foregroundStyle(Palette.houseScreen)
                            .accessibilityAddTraits(.isHeader)
                        Text(PaywallText.message(leadBody))
                            .font(.body)
                            .foregroundStyle(Palette.houseScreen.opacity(0.72))
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    if offersTrial {
                        LeadTimeline(beats: beats)
                            .padding(.horizontal, 24)
                            .padding(.top, 20)
                    }
                    Spacer(minLength: offersTrial ? 20 : 32)
                    Group {
                        if offersTrial { trialActions } else { leadActions }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
                }
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .animation(Motion.adjusted(.easeInOut(duration: Motion.easeSeconds), reduceMotion: reduceMotion), value: offersTrial)
    }

    private var leadActions: some View {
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
            if model.request.required {
                if model.notice != nil || model.running == .restore { finePrintOrNotice }
                requiredActions
                links
            }
        }
    }

    private var trialActions: some View {
        VStack(spacing: 6) {
            startPill
            if model.notice != nil || model.running == .restore {
                finePrintOrNotice
                    .padding(.top, 6)
            }
            Button {
                model.showPages()
            } label: {
                Text(PaywallText.text("paywall.lead.see_all"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(Palette.houseScreen)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .buttonHaptic()
            .disabled(model.busy)
            withoutLocking
            requiredActions
            links
            disclosure
        }
    }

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
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(get: { page }, set: { if let shown = $0 { page = shown } }))
        .scrollIndicators(.hidden)
        .onAppear { seen.insert(page) }
    }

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

    private var pinned: some View {
        VStack(spacing: 14) {
            switch model.plans {
            case .ready:
                if let headline = model.headline {
                    PlanCard(package: headline, eligibility: model.eligibility(for: headline), savings: PaywallStructure.savingsBadge(headline.product, among: model.packages.map(\.product)))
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
            requiredActions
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
                        .frame(minHeight: 44)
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
            .frame(minHeight: 44)
            .background(Palette.house, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.houseScreen.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .disabled(model.busy)
    }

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
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PaywallText.text(accessibility))
    }

    @ViewBuilder private var withoutLocking: some View {
        if model.isLimit, let label = model.request.withoutLockingLabel {
            Button {
                model.continueWithoutLocking()
            } label: {
                Text(label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.houseScreen.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .buttonHaptic()
            .disabled(model.busy)
        }
    }

    private var disclosure: some View {
        Text(disclosureText)
            .font(.caption2)
            .foregroundStyle(Palette.houseScreen.opacity(0.6))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var disclosureText: String {
        guard let package = model.selected else { return PaywallText.text("paywall.terms.generic") }
        let copy = PaywallText.offer(package, model.eligibility(for: package))
        return PaywallText.text("paywall.terms.plan", ["plan": copy.planName, "terms": copy.terms])
    }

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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, detail, perDay, badge].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
    }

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

    @ViewBuilder private func reminderLines(_ timeline: TrialTimeline.Timeline) -> some View {
        switch model.confirmationReminder {
        case .none:
            EmptyView()
        case .promised(let remindAt):
            Text(PaywallText.text("paywall.done.reminder_set", ["date": PaywallDates.date(remindAt)]))
                .foregroundStyle(Palette.houseScreen.opacity(0.75))
            cancelByLine(timeline)
        case .askable(let remindAt):
            cancelByLine(timeline)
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

    private func cancelByLine(_ timeline: TrialTimeline.Timeline) -> some View {
        Text(PaywallText.text("paywall.done.cancel_by", [
            "cancelDate": PaywallDates.date(timeline.cancelBefore),
            "cancelTime": PaywallDates.time(timeline.cancelBefore),
        ]))
        .foregroundStyle(Palette.houseScreen.opacity(0.75))
    }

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
                        .frame(minHeight: 44)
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
                        .frame(minHeight: 44)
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

private struct UndimmedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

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
            .foregroundStyle(disabled ? Palette.houseScreen.opacity(0.7) : Palette.house)
            .background(disabled ? Palette.houseRaised : Palette.houseScreen, in: Capsule())
        }
        .buttonStyle(UndimmedButtonStyle())
        .buttonHaptic()
        .disabled(disabled)
        .accessibilityElement(children: .combine)
    }
}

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

private struct PlanCard: View {
    let package: PaywallPackage
    let eligibility: IntroOfferEligibility?
    let savings: PaywallMessage?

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
                    if let savings {
                        Text(PaywallText.message(savings))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Palette.houseScreen.opacity(0.8))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Palette.accent.opacity(0.22), in: Capsule())
                            .padding(.top, 2)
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
            Palette.houseRaised.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        )
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.12), lineWidth: 1))
    }
}

private struct LeadTimeline: View {
    let beats: [PaywallStructure.LeadBeat]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(beats.enumerated()), id: \.offset) { index, beat in
                HStack(alignment: .top, spacing: 12) {
                    mark(first: index == 0)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(PaywallText.message(beat.title))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.houseScreen)
                        Text(PaywallText.message(beat.detail))
                            .font(.subheadline)
                            .foregroundStyle(Palette.houseScreen.opacity(0.72))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func mark(first: Bool) -> some View {
        ZStack {
            Circle().fill(first ? Palette.accent : Palette.houseScreen.opacity(0.07))
            if first {
                AppIcon.image("checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.house)
            } else {
                Circle().strokeBorder(Palette.houseScreen.opacity(0.5), lineWidth: 1.5)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

private struct LeadLock: View {
    var opened = false
    var compact = false
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AppPile(mood: .started, opened: open || opened)
            .containerRelativeFrame(.vertical) { height, _ in
                compact ? min(170, max(96, height * 0.19)) : min(280, max(160, height * 0.34))
            }
            .task {
                guard !opened, !open else { return }
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(900)) }
                open = true
                Haptic.light()
            }
    }
}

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

private struct LockToOpenVisual: View {
    let shown: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            tile(mood: .locked, callout: PaywallText.text("paywall.page.plan.locked"), lit: false)
            AppIcon.image("arrow.right")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.houseScreen.opacity(0.5))
                .padding(.bottom, 34)
                .offset(x: shown ? 0 : -14)
                .opacity(shown ? 1 : 0)
                .animation(.spring(duration: 0.5, bounce: 0.2).delay(0.15), value: shown)
            tile(mood: shown ? .open : .almost, callout: PaywallText.text("paywall.page.plan.open"), lit: true)
        }
        .padding(.horizontal, 20)
    }

    private func tile(mood: LockMood, callout: String, lit: Bool) -> some View {
        VStack(spacing: 12) {
            Text(callout)
                .font(.caption.weight(.semibold))
                .foregroundStyle(lit ? Palette.house : Palette.houseScreen)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(lit ? Palette.accent : Palette.houseRaised, in: Capsule())
                .fixedSize(horizontal: false, vertical: true)
            HouseLock(size: 44, mood: mood)
                .frame(width: 96, height: 96)
                .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .animation(.easeInOut(duration: 0.5).delay(0.35), value: shown)
        }
        .frame(maxWidth: .infinity)
    }
}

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
        .padding(.vertical, 12)
        .fixedSize()
        .frame(minWidth: 0, maxWidth: .infinity)
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }
}

private struct WeekBarsVisual: View {
    let shown: Bool
    private let heights: [CGFloat] = [0.45, 0.7, 0.55, 0.9, 0.65, 1, 0.8]

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(0..<7, id: \.self) { index in
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Palette.accent.opacity(index == 5 ? 1 : 0.45))
                        .frame(width: 24, height: 130 * heights[index])
                        .scaleEffect(y: shown ? 1 : 0.15, anchor: .bottom)
                        .animation(.spring(duration: 0.6, bounce: 0.25).delay(Double(index) * 0.05), value: shown)
                    Text(letter(index))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                }
            }
        }
        .padding(20)
        .background(Palette.houseRaised.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func letter(_ index: Int) -> String {
        let letters = Calendar.current.veryShortStandaloneWeekdaySymbols
        guard !letters.isEmpty else { return "" }
        return letters[(Calendar.current.firstWeekday - 1 + index) % letters.count]
    }
}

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

    private func offset(_ index: Int) -> CGSize {
        let total = Double(max(passes + freezes, 1))
        let radians = (Double(index) / total * 360 - 90) * .pi / 180
        return CGSize(width: cos(radians) * 105, height: sin(radians) * 105)
    }
}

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
        .padding(.vertical, 8)
    }

    private func screen(_ theme: ShieldSettingsRules.Theme) -> some View {
        let accent = color(theme.accent)
        return VStack(spacing: 12) {
            HouseLock(size: 40, mood: .started, tint: accent)
            Capsule().fill(Palette.houseScreen.opacity(0.7)).frame(width: 74, height: 8)
            Capsule().fill(Palette.houseScreen.opacity(0.35)).frame(width: 56, height: 6)
            Capsule().fill(accent).frame(width: 84, height: 26)
                .padding(.top, 8)
        }
        .frame(width: 128, height: 196)
        .background(color(theme.background), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(accent.opacity(0.4), lineWidth: 1))
    }

    private func color(_ hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return Palette.houseScreen }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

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
        TallStep {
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
                choiceCard
                    .padding(.horizontal, 20)
            }
        } footer: {
            VStack(spacing: 14) {
                HousePill(first: PaywallText.text("paywall.reminder_step.continue"), disabled: busy, action: onContinue)
                Text(PaywallText.text(permission == .granted ? "paywall.reminder_step.granted" : "paywall.reminder_step.ask"))
                    .font(.footnote)
                    .foregroundStyle(Palette.houseScreen.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
    }

    private var mockup: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(Palette.houseRaised.opacity(0.6))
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
            HouseLock(size: 18, mood: .almost)
                .frame(width: 34, height: 34)
                .background(Palette.house, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
