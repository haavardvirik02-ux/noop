package com.noop.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.TrendingDown
import androidx.compose.material.icons.automirrored.filled.TrendingFlat
import androidx.compose.material.icons.automirrored.filled.TrendingUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.IllnessScoreTrend
import com.noop.analytics.IllnessSignalEngine
import com.noop.analytics.V5HealthSignals

// Illness score (always visible) — Compose twin of Strand/Screens/IllnessScoreCard.swift.
//
// The IllnessSignalEngine scores every day 0–100; these views show the number all the time, with the last
// week beside it, so the user can see signals creeping up and ease off BEFORE it gets worse. Banding and
// direction come from the pure IllnessScoreTrend (Swift twin). On-device estimate, not a diagnosis and not
// a probability of being ill.

/** Everything both views render, resolved once so the card and the tile cannot disagree. */
internal data class IllnessScoreSummary(
    val score: Int?,
    val band: IllnessScoreTrend.Band,
    val direction: IllnessScoreTrend.Direction?,
    /** Oldest → newest, today last; null = a day too early in the history to evaluate. */
    val trend: List<Double?>,
) {
    companion object {
        fun from(signals: V5HealthSignals.Snapshot?): IllnessScoreSummary {
            val illness = signals?.illness
            val trusted = signals?.baselineTrusted == true
            val band = illness?.let { IllnessScoreTrend.band(it.score, trusted) } ?: IllnessScoreTrend.Band.LEARNING
            val trend = signals?.illnessTrend.orEmpty()
            return IllnessScoreSummary(
                score = if (illness != null && trusted) IllnessScoreTrend.displayScore(illness.score) else null,
                band = band,
                direction = if (trusted) IllnessScoreTrend.direction(trend) else null,
                trend = trend,
            )
        }
    }
}

private fun illnessBandTint(band: IllnessScoreTrend.Band): Color = when (band) {
    IllnessScoreTrend.Band.LEARNING -> Palette.textTertiary
    IllnessScoreTrend.Band.LOW -> Palette.statusPositive
    IllnessScoreTrend.Band.ELEVATED -> Palette.statusWarning
    IllnessScoreTrend.Band.HIGH -> Palette.statusCritical
}

@StringRes
private fun illnessBandLabel(band: IllnessScoreTrend.Band): Int = when (band) {
    IllnessScoreTrend.Band.LEARNING -> R.string.illness_score_band_learning
    IllnessScoreTrend.Band.LOW -> R.string.illness_score_band_low
    IllnessScoreTrend.Band.ELEVATED -> R.string.illness_score_band_elevated
    IllnessScoreTrend.Band.HIGH -> R.string.illness_score_band_high
}

@StringRes
private fun illnessAdvice(band: IllnessScoreTrend.Band): Int = when (band) {
    IllnessScoreTrend.Band.LEARNING -> R.string.illness_score_advice_learning
    IllnessScoreTrend.Band.LOW -> R.string.illness_score_advice_low
    IllnessScoreTrend.Band.ELEVATED -> R.string.illness_score_advice_elevated
    IllnessScoreTrend.Band.HIGH -> R.string.illness_score_advice_high
}

@StringRes
private fun illnessDirectionLabel(direction: IllnessScoreTrend.Direction): Int = when (direction) {
    IllnessScoreTrend.Direction.RISING -> R.string.illness_score_rising
    IllnessScoreTrend.Direction.STEADY -> R.string.illness_score_steady
    IllnessScoreTrend.Direction.FALLING -> R.string.illness_score_falling
}

private fun illnessDirectionIcon(direction: IllnessScoreTrend.Direction): ImageVector = when (direction) {
    IllnessScoreTrend.Direction.RISING -> Icons.AutoMirrored.Filled.TrendingUp
    IllnessScoreTrend.Direction.STEADY -> Icons.AutoMirrored.Filled.TrendingFlat
    IllnessScoreTrend.Direction.FALLING -> Icons.AutoMirrored.Filled.TrendingDown
}

/** One combined screen-reader sentence for the card and the tile. */
@Composable
private fun illnessAccessibilityText(summary: IllnessScoreSummary): String {
    val parts = mutableListOf(stringResource(R.string.illness_score_title))
    summary.score?.let { parts.add(stringResource(R.string.illness_score_out_of_100, it)) }
    parts.add(stringResource(illnessBandLabel(summary.band)))
    summary.direction?.let { parts.add(stringResource(illnessDirectionLabel(it))) }
    parts.add(stringResource(illnessAdvice(summary.band)))
    return parts.joinToString(". ")
}

/** Seven small bars, one per day, height = score / 100; a day with no evaluation is a short neutral stub. */
@Composable
private fun IllnessScoreBars(trend: List<Double?>, trusted: Boolean, height: Dp = 36.dp) {
    Row(
        modifier = Modifier.height(height),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        for (score in trend) {
            val fraction = score?.let { (it / 100.0).coerceIn(0.06, 1.0) } ?: 0.06
            val color = if (score == null) Palette.surfaceInset
            else illnessBandTint(IllnessScoreTrend.band(score, trusted))
            Box(
                Modifier
                    .width(6.dp)
                    .height(height * fraction.toFloat())
                    .background(color, RoundedCornerShape(2.dp)),
            )
        }
    }
}

/** Full card, mounted at the top of Health's skin-temperature section. */
@Composable
internal fun IllnessScoreCard(summary: IllnessScoreSummary) {
    val tint = illnessBandTint(summary.band)
    val a11y = illnessAccessibilityText(summary)
    NoopCard(
        modifier = Modifier.clearAndSetSemantics { contentDescription = a11y },
        padding = 14.dp,
        tint = tint,
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Overline(stringResource(R.string.illness_score_title))
                Spacer(Modifier.weight(1f))
                Overline(stringResource(R.string.illness_score_last_7_days))
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(summary.score?.toString() ?: "–", style = NoopType.number(40f), color = tint)
                        Text("/100", style = NoopType.subhead, color = Palette.textTertiary)
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(stringResource(illnessBandLabel(summary.band)), style = NoopType.headline, color = Palette.textPrimary)
                        summary.direction?.let { direction ->
                            Icon(illnessDirectionIcon(direction), contentDescription = null,
                                tint = Palette.textSecondary, modifier = Modifier.size(14.dp))
                            Text(stringResource(illnessDirectionLabel(direction)), style = NoopType.caption,
                                color = Palette.textSecondary)
                        }
                    }
                }
                IllnessScoreBars(summary.trend, trusted = summary.band != IllnessScoreTrend.Band.LEARNING, height = 44.dp)
            }
            Text(stringResource(illnessAdvice(summary.band)), style = NoopType.subhead, color = Palette.textSecondary)
            Text(stringResource(R.string.illness_score_explainer), style = NoopType.caption, color = Palette.textTertiary)
        }
    }
}

/**
 * Compact Today tile (`TodaySection.ILLNESS_SCORE`): number, band, trend bars and the one-line advice.
 * Tapping it opens [IllnessScoreDetailSheet]. Twin of iOS IllnessScoreHomeSection.
 */
@Composable
internal fun IllnessScoreTile(summary: IllnessScoreSummary, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val tint = illnessBandTint(summary.band)
    val a11y = illnessAccessibilityText(summary)
    val openLabel = stringResource(R.string.illness_score_open_details)
    NoopCard(
        modifier = modifier
            .clickable(onClickLabel = openLabel, onClick = onOpen)
            .clearAndSetSemantics {
                contentDescription = a11y
                onClick(label = openLabel) { onOpen(); true }
            },
        padding = 14.dp,
        tint = tint,
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Overline(stringResource(R.string.illness_score_title))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(summary.score?.toString() ?: "–", style = NoopType.number(28f), color = tint)
                    Text(stringResource(illnessBandLabel(summary.band)), style = NoopType.headline, color = Palette.textPrimary)
                    summary.direction?.let { direction ->
                        Icon(illnessDirectionIcon(direction), contentDescription = null,
                            tint = Palette.textSecondary, modifier = Modifier.size(14.dp))
                    }
                }
                Text(stringResource(illnessAdvice(summary.band)), style = NoopType.caption,
                    color = Palette.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            IllnessScoreBars(summary.trend, trusted = summary.band != IllnessScoreTrend.Band.LEARNING)
        }
    }
}

/**
 * What opening the tile shows: the full card, each of the last seven days with its own score (newest
 * first), and, when the engine has something to say, the Heads-Up card's breakdown. [dayKeys] are the
 * "yyyy-MM-dd" keys of the cached history, oldest → newest, aligned to the END of the trend. Twin of iOS
 * IllnessScoreDetailView.
 */
@Composable
internal fun IllnessScoreDetailSheet(
    signals: V5HealthSignals.Snapshot?,
    dayKeys: List<String>,
    onDismiss: () -> Unit,
) {
    val summary = IllnessScoreSummary.from(signals)
    val trend = summary.trend
    val keys = dayKeys.takeLast(trend.size)
    val trusted = summary.band != IllnessScoreTrend.Band.LEARNING
    NoopBottomSheet(onDismiss = onDismiss) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.sectionGap)) {
            IllnessScoreCard(summary)
            if (trend.isNotEmpty() && keys.size == trend.size) {
                NoopCard {
                    Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
                        Overline(stringResource(R.string.illness_score_last_7_days))
                        for (i in trend.indices.reversed()) {
                            val score = trend[i]
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                Text(illnessDayLabel(keys[i]), style = NoopType.subhead, color = Palette.textSecondary,
                                    modifier = Modifier.weight(1f))
                                if (score != null && trusted) {
                                    val band = IllnessScoreTrend.band(score, trusted)
                                    Text(stringResource(illnessBandLabel(band)), style = NoopType.caption,
                                        color = Palette.textTertiary)
                                    Text(IllnessScoreTrend.displayScore(score).toString(), style = NoopType.headline,
                                        color = illnessBandTint(band))
                                } else {
                                    Text("–", style = NoopType.headline, color = Palette.textTertiary)
                                }
                            }
                        }
                    }
                }
            }
            signals?.illness?.let { illness ->
                if (illness.level != IllnessSignalEngine.Level.QUIET) {
                    HeadsUpCard(result = illness, distance = signals.illnessDistance)
                }
            }
        }
    }
}

/** "Fri 23 Oct" from a "yyyy-MM-dd" key, in the device language. */
private fun illnessDayLabel(key: String): String = runCatching {
    java.time.LocalDate.parse(key)
        .format(java.time.format.DateTimeFormatter.ofPattern("EEE d MMM", java.util.Locale.getDefault()))
}.getOrDefault(key)
