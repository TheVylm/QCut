package com.qcut.editor.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object QCutColors {
    val Background = Color(0xFF101118)
    val Surface = Color(0xFF191B25)
    val SurfaceElevated = Color(0xFF252837)
    val Hairline = Color(0xFF343747)
    val TextPrimary = Color(0xFFF4F3FA)
    val TextSecondary = Color(0xFFACB0C4)
    val Accent = Color(0xFFC6F984)
    val OnAccent = Color(0xFF17230D)
    val Lavender = Color(0xFFD4C8FF)
    val Stage = Color(0xFF0A0B10)
    val SafeZoneWarning = Color(0xFFFFB340)
    val Danger = Color(0xFFFF453A)
}

private val QCutDarkScheme = darkColorScheme(
    primary = QCutColors.Accent,
    onPrimary = QCutColors.OnAccent,
    primaryContainer = QCutColors.SurfaceElevated,
    onPrimaryContainer = QCutColors.Accent,
    secondary = QCutColors.Lavender,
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
