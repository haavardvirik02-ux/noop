package com.noop.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.RemoveCircleOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.AlcoholReadiness
import kotlin.math.ceil

// Drink readiness (Today section) — Compose twin of Strand/Screens/AlcoholReadinessCard.swift.
// "How ready is my body for a drink tonight?": a 0–100 score, a ready / go easy / skip-tonight band, the
// reasons behind it and the user's own typical recovery time. The inputs are evidence-based; the weights
// are a rule of thumb, which the footer says. Wellness only, never a safe-amount claim.

private fun readinessTint(level: AlcoholReadiness.Level?): Color = when (level) {
    AlcoholReadiness.Level.READY -> Palette.statusPositive
    AlcoholReadiness.Level.GO_EASY -> Palette.statusWarning
    AlcoholReadiness.Level.SKIP -> Palette.statusCritical
    null -> Palette.textTertiary
}

@StringRes
private fun readinessLabel(level: AlcoholReadiness.Level?): Int = when (level) {
    AlcoholReadiness.Level.READY -> R.string.drink_readiness_ready
    AlcoholReadiness.Level.GO_EASY -> R.string.drink_readiness_go_easy
    AlcoholReadiness.Level.SKIP -> R.string.drink_readiness_skip
    null -> R.string.illness_score_band_learning
}

@StringRes
private fun readinessAdvice(level: AlcoholReadiness.Level?): Int = when (level) {
    AlcoholReadiness.Level.READY -> R.string.drink_readiness_advice_ready
    AlcoholReadiness.Level.GO_EASY -> R.string.drink_readiness_advice_go_easy
    AlcoholReadiness.Level.SKIP -> R.string.drink_readiness_advice_skip
    null -> R.string.drink_readiness_advice_learning
}

@Composable
private fun reasonText(reason: AlcoholReadiness.Reason): String = when (reason) {
    AlcoholReadiness.Reason.StillRecovering -> stringResource(R.string.drink_readiness_reason_recovering)
    AlcoholReadiness.Reason.IllnessHigh -> stringResource(R.string.drink_readiness_reason_illness_high)
    AlcoholReadiness.Reason.IllnessElevated -> stringResource(R.string.drink_readiness_reason_illness_elevated)
    AlcoholReadiness.Reason.HrvLow -> stringResource(R.string.drink_readiness_reason_hrv_low)
    AlcoholReadiness.Reason.HrvVeryLow -> stringResource(R.string.drink_readiness_reason_hrv_very_low)
    AlcoholReadiness.Reason.RestingHRHigh -> stringResource(R.string.drink_readiness_reason_rhr_high)
    AlcoholReadiness.Reason.RestingHRVeryHigh -> stringResource(R.string.drink_readiness_reason_rhr_very_high)
    is AlcoholReadiness.Reason.RecentDrinking ->
        stringResource(R.string.drink_readiness_reason_recent, reason.count)
}

/** Drink readiness tile (`TodaySection.ALCOHOL_READINESS`). */
@Composable
internal fun AlcoholReadinessCard(result: AlcoholReadiness.Result?, modifier: Modifier = Modifier) {
    val level = result?.level
    val tint = readinessTint(level)
    NoopCard(modifier = modifier, padding = 14.dp, tint = tint) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            Overline(stringResource(R.string.drink_readiness_title))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(result?.score?.toString() ?: "–", style = NoopType.number(28f), color = tint)
                Text(stringResource(readinessLabel(level)), style = NoopType.headline, color = Palette.textPrimary)
            }
            Text(stringResource(readinessAdvice(level)), style = NoopType.subhead, color = Palette.textSecondary)
            val reasons = result?.reasons.orEmpty()
            if (reasons.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    for (reason in reasons) {
                        Row(verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Icon(Icons.Filled.RemoveCircleOutline, contentDescription = null,
                                tint = Palette.textSecondary, modifier = Modifier.size(14.dp))
                            Text(reasonText(reason), style = NoopType.caption, color = Palette.textSecondary)
                        }
                    }
                }
            }
            // Only when drinking usually costs at least a night — "about 0 nights" reads as nonsense.
            result?.typicalNightsToRecover?.let { ceil(it).toInt() }?.takeIf { it >= 1 }?.let { nights ->
                Text(stringResource(R.string.drink_readiness_typical_recovery, nights),
                    style = NoopType.caption, color = Palette.textSecondary)
            }
            Text(stringResource(R.string.drink_readiness_footer), style = NoopType.caption, color = Palette.textTertiary)
        }
    }
}
