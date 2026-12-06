package com.qcut.editor.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object QCutColors {
    val Background = Color(0xFF000000)
    val Surface = Color(0xFF141416)
    val SurfaceElevated = Color(0xFF1C1C1E)
    val Hairline = Color(0x18FFFFFF)
    val TextPrimary = Color(0xFFFFFFFF)
    val TextSecondary = Color(0xFF8E8E93)
    val Accent = Color(0xFF0A84FF)
    val SafeZoneWarning = Color(0xFFFFB340)
    val Danger = Color(0xFFFF453A)
}

private val QCutDarkScheme = darkColorScheme(
    primary = QCutColors.Accent,
    onPrimary = QCutColors.TextPrimary,
    background = QCutColors.Background,
    onBackground = QCutColors.TextPrimary,
    surface = QCutColors.Surface,
    onSurface = QCutColors.TextPrimary,
    surfaceVariant = QCutColors.SurfaceElevated,
    onSurfaceVariant = QCutColors.TextSecondary,
    outline = QCutColors.Hairline,
    error = QCutColors.Danger
)

@Composable
fun QCutTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = QCutDarkScheme,
        content = content
    )
}
