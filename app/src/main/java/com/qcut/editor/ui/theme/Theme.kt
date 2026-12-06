package com.qcut.editor.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object QCutColors {
    val Background = Color(0xFF111112)
    val Surface = Color(0xFF1A1A1B)
    val SurfaceElevated = Color(0xFF272728)
    val Hairline = Color(0xFF323233)
    val Outline = Color(0xFF535354)
    val TextPrimary = Color(0xFFF5F5F5)
    val TextSecondary = Color(0xFFABABAE)
    val Accent = Color(0xFFB698F7)
    val OnAccent = Color(0xFF211539)
    val Stage = Color(0xFF080809)
    val Timeline = Color(0xFF111112)
    val SafeZoneWarning = Color(0xFFFFB340)
    val Danger = Color(0xFFFF453A)
}

private val QCutDarkScheme = darkColorScheme(
    primary = QCutColors.Accent,
    onPrimary = QCutColors.OnAccent,
    primaryContainer = QCutColors.SurfaceElevated,
    onPrimaryContainer = QCutColors.Accent,
    secondary = QCutColors.Accent,
    secondaryContainer = QCutColors.SurfaceElevated,
    onSecondaryContainer = QCutColors.TextPrimary,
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
