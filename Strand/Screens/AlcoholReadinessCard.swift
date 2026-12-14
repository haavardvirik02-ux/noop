import SwiftUI
import StrandAnalytics
import StrandDesign

// MARK: - Drink readiness (Today section)
//
// "How ready is my body for a drink tonight?" — renders `AppModel.alcoholReadiness` (AlcoholReadiness):
// a 0–100 score, a ready / go easy / skip-tonight band, the reasons behind it, and the user's own typical
// recovery time once enough drinking nights are logged. The inputs are evidence-based; the weights are a
// rule of thumb, which the footer says. Wellness only, never a safe-amount claim.
// Compose twin: android/app/src/main/java/com/noop/ui/AlcoholReadinessCard.kt.

/// Today section host: reads the published result so the Today views don't need to hold AppModel.
struct AlcoholReadinessHomeSection: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        AlcoholReadinessCard(result: model.alcoholReadiness)
    }
}

struct AlcoholReadinessCard: View {
    let result: AlcoholReadiness.Result?

    private var tint: Color {
        switch result?.level {
        case .ready?:  return StrandPalette.statusPositive
        case .goEasy?: return StrandPalette.statusWarning
        case .skip?:   return StrandPalette.statusCritical
        case nil:      return StrandPalette.textTertiary
        }
    }

    var body: some View {
        NoopCard(padding: 14, tint: tint) {
            VStack(alignment: .leading, spacing: NoopMetrics.gap) {
                Text("Drink readiness").strandOverline()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(result?.score.map(String.init) ?? "–")
                        .font(StrandFont.rounded(28))
                        .foregroundStyle(tint)
                        .monospacedDigit()
                    Text(levelLabel)
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                }
                Text(advice)
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let reasons = result?.reasons, !reasons.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
                            Label(Self.text(for: reason), systemImage: "minus.circle")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                }
                // Only when drinking usually costs at least a night — "about 0 nights" reads as nonsense.
                if let nights = result?.typicalNightsToRecover, Int(nights.rounded(.up)) >= 1 {
                    Text("You usually need about \(Int(nights.rounded(.up))) nights to get back to normal after drinking.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Based on your own HRV, resting heart rate, illness score and logged drinks. A rule of thumb, not medical advice.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var levelLabel: String {
        switch result?.level {
        case .ready?:  return String(localized: "Ready")
        case .goEasy?: return String(localized: "Go easy")
        case .skip?:   return String(localized: "Skip tonight")
        case nil:      return String(localized: "Learning")
        }
    }

    private var advice: String {
        switch result?.level {
        case .ready?:
            return String(localized: "Your body is in good shape to handle a drink tonight.")
        case .goEasy?:
            return String(localized: "Something is off today. If you drink, keep it light.")
        case .skip?:
            return String(localized: "Your body is already under strain. Tonight is a good night to skip it.")
        case nil:
            return String(localized: "Needs about a week of nights to learn your normal.")
        }
    }

    static func text(for reason: AlcoholReadiness.Reason) -> String {
        switch reason {
        case .stillRecovering:   return String(localized: "Still recovering from your last drinking night")
        case .illnessHigh:       return String(localized: "Illness score is high")
        case .illnessElevated:   return String(localized: "Illness score is elevated")
        case .hrvLow:            return String(localized: "HRV is below your normal")
        case .hrvVeryLow:        return String(localized: "HRV is well below your normal")
        case .restingHRHigh:     return String(localized: "Resting heart rate is above your normal")
        case .restingHRVeryHigh: return String(localized: "Resting heart rate is well above your normal")
        case .recentDrinking(let count):
            return String(localized: "Drank on \(count) of the last 3 days")
        }
    }
}
