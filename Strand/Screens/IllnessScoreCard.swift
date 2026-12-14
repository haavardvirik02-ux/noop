import SwiftUI
import StrandAnalytics
import StrandDesign

// MARK: - Illness score (always visible)
//
// The IllnessSignalEngine scores every day 0–100, but the number used to stay hidden until the engine
// raised. These views show it all the time, with the last week beside it, so the user can see signals
// creeping up and ease off BEFORE it gets worse. They only present `AppModel.illnessSignal` /
// `illnessTrend`; banding and direction come from the pure `IllnessScoreTrend` (Kotlin twin on Android).
//
//   • IllnessScoreCard — full card at the top of Health's skin-temperature section.
//   • IllnessScoreTile — compact Today section (`TodaySection.illnessScore`).
//
// On-device estimate, not a diagnosis and not a probability of being ill.

/// Everything both views render, resolved once so the card and the tile cannot disagree.
struct IllnessScoreSummary: Equatable {
    let score: Int?
    let band: IllnessScoreTrend.Band
    let direction: IllnessScoreTrend.Direction?
    /// Oldest → newest, today last; nil = a day too early in the history to evaluate.
    let trend: [Double?]
    let firedSignals: [String]

    init(result: IllnessSignalEngine.Result?, trend: [AppModel.IllnessTrendPoint]) {
        let trusted = result.map { $0.message != .learningBaseline } ?? false
        self.band = result.map { IllnessScoreTrend.band(score: $0.score, baselineTrusted: trusted) } ?? .learning
        self.score = (result != nil && trusted) ? result.map { IllnessScoreTrend.displayScore($0.score) } : nil
        let scores = trend.map(\.score)
        self.trend = scores
        self.direction = trusted ? IllnessScoreTrend.direction(scores) : nil
        self.firedSignals = result?.firedSignals ?? []
    }

    var tint: Color { Self.tint(for: band) }

    static func tint(for band: IllnessScoreTrend.Band) -> Color {
        switch band {
        case .learning: return StrandPalette.textTertiary
        case .low:      return StrandPalette.statusPositive
        case .elevated: return StrandPalette.statusWarning
        case .high:     return StrandPalette.statusCritical
        }
    }

    var bandLabel: String { Self.label(for: band) }

    static func label(for band: IllnessScoreTrend.Band) -> String {
        switch band {
        case .learning: return String(localized: "Learning")
        case .low:      return String(localized: "Low")
        case .elevated: return String(localized: "Elevated")
        case .high:     return String(localized: "High")
        }
    }

    var advice: String {
        switch band {
        case .learning:
            return String(localized: "Still learning your baseline. The score needs about 14 nights of data.")
        case .low:
            return String(localized: "Your signals are in their normal range.")
        case .elevated:
            return String(localized: "Signals are creeping up. An easier day, extra sleep and fluids can help keep it from building.")
        case .high:
            return String(localized: "Several signals are well above your baseline. Consider resting today.")
        }
    }

    var directionLabel: String? {
        switch direction {
        case .rising?:  return String(localized: "Rising")
        case .steady?:  return String(localized: "Steady")
        case .falling?: return String(localized: "Falling")
        case nil:       return nil
        }
    }

    var directionGlyph: String {
        switch direction {
        case .rising?:  return "arrow.up.right"
        case .falling?: return "arrow.down.right"
        default:        return "arrow.right"
        }
    }

    var accessibilityText: String {
        var parts = [String(localized: "Illness score")]
        if let score { parts.append(String(localized: "\(score) out of 100")) }
        parts.append(bandLabel)
        if let directionLabel { parts.append(directionLabel) }
        parts.append(advice)
        return parts.joined(separator: ". ")
    }
}

/// Seven small bars, one per day, height = score / 100. A day with no evaluation shows as a short
/// neutral stub so the week keeps its shape.
private struct IllnessScoreBars: View {
    let trend: [Double?]
    let trusted: Bool
    var height: CGFloat = 36

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(trend.enumerated()), id: \.offset) { _, score in
                let fraction = score.map { max(0.06, min(1, $0 / 100)) } ?? 0.06
                let band = score.map { IllnessScoreTrend.band(score: $0, baselineTrusted: trusted) } ?? .learning
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(score == nil ? StrandPalette.surfaceInset : IllnessScoreSummary.tint(for: band))
                    .frame(width: 6, height: height * fraction)
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Full card, mounted at the top of Health's skin-temperature section.
struct IllnessScoreCard: View {
    let summary: IllnessScoreSummary

    var body: some View {
        NoopCard(padding: 14, tint: summary.tint) {
            VStack(alignment: .leading, spacing: NoopMetrics.gap) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Illness score").strandOverline()
                    Spacer(minLength: 0)
                    Text("Last 7 days").strandOverline()
                }
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(summary.score.map(String.init) ?? "–")
                                .font(StrandFont.rounded(40))
                                .foregroundStyle(summary.tint)
                                .monospacedDigit()
                            Text(verbatim: "/100")
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                        HStack(spacing: 6) {
                            Text(summary.bandLabel)
                                .font(StrandFont.headline)
                                .foregroundStyle(StrandPalette.textPrimary)
                            if let direction = summary.directionLabel {
                                Label(direction, systemImage: summary.directionGlyph)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    IllnessScoreBars(trend: summary.trend, trusted: summary.band != .learning, height: 44)
                }
                Text(summary.advice)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("How far your resting HR, HRV, skin temperature and respiration sit from your own baseline, in the direction illness tends to push them. On-device estimate, not a diagnosis or a probability.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilityText)
    }
}

/// Compact Today tile: number, band, trend bars and the one-line advice.
struct IllnessScoreTile: View {
    let summary: IllnessScoreSummary

    var body: some View {
        NoopCard(padding: 14, tint: summary.tint) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Illness score").strandOverline()
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(summary.score.map(String.init) ?? "–")
                            .font(StrandFont.rounded(28))
                            .foregroundStyle(summary.tint)
                            .monospacedDigit()
                        Text(summary.bandLabel)
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textPrimary)
                        if summary.direction != nil {
                            Image(systemName: summary.directionGlyph)
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                    Text(summary.advice)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                IllnessScoreBars(trend: summary.trend, trusted: summary.band != .learning)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilityText)
    }
}

/// The Today section host: reads the published score from `AppModel` so the Today views don't need to
/// hold it. Renders the tile in every state, including learning; tapping it opens the detail sheet.
struct IllnessScoreHomeSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var detailPresented = false

    var body: some View {
        Button { detailPresented = true } label: {
            IllnessScoreTile(summary: IllnessScoreSummary(result: model.illnessSignal, trend: model.illnessTrend))
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens the illness score details"))
        .sheet(isPresented: $detailPresented) {
            IllnessScoreDetailView()
                .environmentObject(model)
        }
    }
}

/// What opening the tile shows: the full card, each of the last seven days with its own score, and,
/// when the engine has something to say, the Heads-Up card's "signals up" / "explained by" breakdown.
/// Every number comes from the same `AppModel.illnessSignal` / `illnessTrend` the tile renders.
struct IllnessScoreDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var summary: IllnessScoreSummary {
        IllnessScoreSummary(result: model.illnessSignal, trend: model.illnessTrend)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                    IllnessScoreCard(summary: summary)
                    if !model.illnessTrend.isEmpty {
                        dailyScores
                    }
                    if let illness = model.illnessSignal, illness.level != .quiet {
                        HeadsUpCard(result: illness, distance: model.illnessDistance)
                    }
                }
                .padding(NoopMetrics.screenPadding)
            }
            #if os(iOS)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            #endif
            .background(StrandPalette.surfaceBase)
            .navigationTitle(Text("Illness score"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: NoopMetrics.detailSheetMinWidth,
               minHeight: NoopMetrics.detailSheetMinHeight)
        #endif
    }

    /// One row per trend day, newest first, so "how has this moved" reads top-down.
    private var dailyScores: some View {
        let trusted = summary.band != .learning
        return NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.gap) {
                Text("Last 7 days").strandOverline()
                ForEach(model.illnessTrend.reversed(), id: \.day) { point in
                    let band = point.score.map { IllnessScoreTrend.band(score: $0, baselineTrusted: trusted) }
                    HStack(spacing: 10) {
                        Text(Self.dayLabel(point.day))
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Spacer(minLength: 0)
                        if let score = point.score, let band, trusted {
                            Text(IllnessScoreSummary.label(for: band))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                            Text(verbatim: "\(IllnessScoreTrend.displayScore(score))")
                                .font(StrandFont.headline)
                                .foregroundStyle(IllnessScoreSummary.tint(for: band))
                                .monospacedDigit()
                                .frame(minWidth: 32, alignment: .trailing)
                        } else {
                            Text(verbatim: "–")
                                .font(StrandFont.headline)
                                .foregroundStyle(StrandPalette.textTertiary)
                                .frame(minWidth: 32, alignment: .trailing)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Fri 23 Oct" from a "yyyy-MM-dd" key, in the reader's language.
    private static func dayLabel(_ key: String) -> String {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return key }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)
            .locale(AppLanguage.activeLocale))
    }
}
