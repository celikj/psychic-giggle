import SwiftUI

// The weekly report cover (roadmap P2-06b): the layout of the plan's "The
// screen, part by part" (docs/research/native-weekly-report-plan.md) over
// `WeeklyReportModel`, with the copy of `WeeklyReportText` and
// `WeeklyReportFormat`. A full screen cover over the native shell (P3-01b),
// shown by `WeeklyReportPresenter` (NativeRouter.swift) when the day-7 check
// says so or the Settings row opens it.
//
// The App scheme cannot build for the simulator, so the view itself is
// checked on a device (the plan's list); its decisions are tested in
// `WeeklyReportModelTests`, `WeeklyReportRulesTests`,
// `WeeklyReportTextTests` and `WeeklyReportFormatTests`.
//
// - Top to bottom in a scroll: the title, the headline ("about N times", or
//   the zero sentence), the count note, the chart, the tiles, and for the
//   day-7 report the offer block. A safe-area close button on every cover.
// - The chart is the per-day breakdown, which is Premium (D4): with the
//   values over the bars for a subscriber, and for a free user the same bars
//   out of focus, no value shown or read, with the teaser's "See Premium".
// - Dynamic Type: everything scales with the system sizes, nothing is cut;
//   from the accessibility sizes the chart becomes a list and the tiles a
//   column, so long text wraps instead of being squeezed.
// - Guideline 3.1.2(c) by construction: the trial button carries the
//   paywall's own line under its words, in the same size and colour.

/// The weekly report cover's view.
public struct WeeklyReportView: View {
    let model: WeeklyReportModel
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(model: WeeklyReportModel) {
        self.model = model
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            Palette.page.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    chart
                    tileRow
                    offerBlock
                }
                .padding(.horizontal, 24)
                .padding(.top, 56)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Inside the top safe area, so below the status bar or the Dynamic Island.
            closeButton
        }
        .onAppear { model.appear() }
        // The cover's own root: the report reads rounded like every screen (P3-07).
        .fontDesign(.rounded)
    }

    private func text(_ key: String, _ values: [String: String] = [:]) -> String {
        WeeklyReportText.text(key, appName: model.appName, values: values, locale: locale)
    }

    // MARK: Chrome and header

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
        .accessibilityLabel(text("weekly_report.close"))
        .padding(.trailing, 8)
        .padding(.top, 8)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text("weekly_report.title"))
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(WeeklyReportFormat.headline(model.presentation.report, appName: model.appName, locale: locale))
                .font(.title.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(text("weekly_report.count_note"))
                .font(.footnote)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: The chart (Premium: the values; free: the blurred teaser)

    private var chart: some View {
        let unlocked = model.breakdownUnlocked
        return VStack(alignment: .leading, spacing: 12) {
            Text(text(unlocked ? "weekly_report.chart.title" : "weekly_report.breakdown.title"))
                .font(.headline)
            if typeSize.isAccessibilitySize {
                chartRows
            } else {
                chartColumns
            }
            if unlocked {
                Text(text("weekly_report.chart.today_note"))
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(text("weekly_report.breakdown.body"))
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(text("weekly_report.breakdown.cta")) { model.openPaywall() }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(!model.canOpenPaywall)
            }
        }
    }

    /// The chart's height a bar takes. A day with nothing counted is the flat mark at the baseline, never a bar with a value.
    private static let chartHeight: CGFloat = 120
    private static let flatMarkHeight: CGFloat = 3

    private func barHeight(_ bar: WeeklyReportRules.Bar, tallest: Int) -> CGFloat {
        let fraction = WeeklyReportRules.barFraction(count: bar.count, tallest: tallest)
        return fraction == 0 ? Self.flatMarkHeight : max(10, Self.chartHeight * fraction)
    }

    private func barColour(_ bar: WeeklyReportRules.Bar) -> Color {
        if bar.count == 0 { return Color(.tertiarySystemFill) }
        return bar.isToday ? Color.accentColor : Color.accentColor.opacity(0.45)
    }

    /// The bar itself: out of focus on a free view, so nothing in it can be read as a number.
    private func barShape(_ bar: WeeklyReportRules.Bar, width: CGFloat? = nil) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(barColour(bar))
            .frame(width: width)
            .blur(radius: model.breakdownUnlocked ? 0 : 6)
    }

    private var chartColumns: some View {
        let bars = model.presentation.report.week.bars
        let tallest = bars.map(\.count).max() ?? 0
        let unlocked = model.breakdownUnlocked
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(bars, id: \.date) { bar in
                VStack(spacing: 6) {
                    if unlocked {
                        Text(verbatim: WeeklyReportFormat.barValue(bar, locale: locale))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(bar.isToday ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Palette.textSecondaryColor))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    barShape(bar)
                        .frame(height: barHeight(bar, tallest: tallest))
                    Text(verbatim: WeeklyReportFormat.barCaption(bar, appName: model.appName, locale: locale))
                        .font(.caption2)
                        .foregroundStyle(bar.isToday ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Palette.textSecondaryColor))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(unlocked ? WeeklyReportFormat.barLabel(bar, appName: model.appName, locale: locale) : "")
                .accessibilityHidden(!unlocked)
            }
        }
    }

    /// The chart from the accessibility sizes: one row a day, so nothing is squeezed.
    private var chartRows: some View {
        let bars = model.presentation.report.week.bars
        let tallest = bars.map(\.count).max() ?? 0
        let unlocked = model.breakdownUnlocked
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(bars, id: \.date) { bar in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: unlocked
                        ? WeeklyReportFormat.barLabel(bar, appName: model.appName, locale: locale)
                        : WeeklyReportFormat.barCaption(bar, appName: model.appName, locale: locale))
                        .font(.subheadline)
                    GeometryReader { proxy in
                        barShape(bar, width: max(Self.flatMarkHeight, proxy.size.width * WeeklyReportRules.barFraction(count: bar.count, tallest: tallest)))
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: unlocked ? .combine : .ignore)
                .accessibilityHidden(!unlocked)
            }
        }
    }

    // MARK: The tiles

    private struct Tile: Identifiable {
        let id: String
        let value: String
        let label: String
    }

    private var tiles: [Tile] {
        let completions = model.presentation.report.completions
        var list: [Tile] = []
        // At zero the streak tile is left out: the screen never shows a "0 day" streak.
        if completions.bestStreak > 0 {
            list.append(Tile(
                id: "streak",
                value: WeeklyReportFormat.streakValue(completions.bestStreak, appName: model.appName, locale: locale),
                label: text("weekly_report.tiles.streak")
            ))
        }
        list.append(Tile(id: "done", value: WeeklyReportFormat.number(completions.total, locale: locale), label: text("weekly_report.tiles.done")))
        list.append(Tile(
            id: "active",
            value: WeeklyReportFormat.activeDaysValue(completions.activeDays, appName: model.appName, locale: locale),
            label: text("weekly_report.tiles.active_days")
        ))
        return list
    }

    private var tileRow: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    ForEach(tiles) { tile($0) }
                }
            } else {
                HStack(spacing: 12) {
                    ForEach(tiles) { tile($0) }
                }
            }
        }
    }

    private func tile(_ item: Tile) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: item.value)
                .font(.title2.weight(.bold))
            Text(verbatim: item.label)
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.surface))
        .accessibilityElement(children: .combine)
    }

    // MARK: The offer block (the day-7 report, free users)

    @ViewBuilder private var offerBlock: some View {
        if model.showsOfferBlock {
            VStack(alignment: .leading, spacing: 16) {
                Text(text("weekly_report.offer.body"))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                offerButton
                Button(text("weekly_report.not_now")) { model.close() }
                    .font(.body)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Palette.surface))
        }
    }

    /// One button: the trial's, with the paywall's own line under its words (the amount billed after the trial, never smaller or dimmer than the words above it), or the plans'.
    private var offerButton: some View {
        Button {
            model.openPaywall()
        } label: {
            VStack(spacing: 2) {
                switch model.presentation.offer {
                case .freeTrial(let note):
                    Text(verbatim: text("weekly_report.offer.trial_cta"))
                        .font(.headline)
                    Text(verbatim: note)
                        .font(.headline)
                case .plans:
                    Text(verbatim: text("weekly_report.offer.plans_cta"))
                        .font(.headline)
                case .none, .teaser:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .multilineTextAlignment(.center)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!model.canOpenPaywall)
        .accessibilityElement(children: .combine)
    }
}
