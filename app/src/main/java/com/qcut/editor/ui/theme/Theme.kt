package com.qcut.editor.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object QCutColors {
    val Background = Color(0xFF171819)
    val Surface = Color(0xFF202223)
    val SurfaceElevated = Color(0xFF2C2F31)
    val Hairline = Color(0xFF373A3D)
    val Outline = Color(0xFF54595D)
    val TextPrimary = Color(0xFFF3F4F4)
    val TextSecondary = Color(0xFFA8ADB0)
    val Accent = Color(0xFF8FBBF5)
    val OnAccent = Color(0xFF102339)
    val Stage = Color(0xFF0F1011)
    val Timeline = Color(0xFF161819)
    val SafeZoneWarning = Color(0xFFFFB340)
    val Danger = Color(0xFFFF453A)
}

private val QCutDarkScheme = darkColorScheme(
    primary = QCutColors.Accent,
    onPrimary = QCutColors.OnAccent,
    primaryContainer = QCutColors.SurfaceElevated,
    onPrimaryContainer = QCutColors.Accent,
    secondary = QCutColors.Accent,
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
