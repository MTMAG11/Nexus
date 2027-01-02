package app.nexus.student.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.nexus.student.core.J

fun hex(s: String?, d: Color = Color.Gray): Color = try { if (s.isNullOrEmpty()) d else Color(android.graphics.Color.parseColor(s)) } catch (_: IllegalArgumentException) { d }

/** A theme as the core worked it out: colours that can be read on this ground, corners, type. Drawn, never decided, here. */
@Immutable data class Look(val j: J) {
    val id = j.text("id"); val name = j.text("name"); val chosen = j.text("chosen"); val dark = j.flag("dark")
    val ground = hex(j.text("ground"), Color(0xfff2f2ef)); val panel = hex(j.text("panel"), Color.White); val raised = hex(j.text("raised"), Color(0xffecebe7))
    val ink = hex(j.text("ink"), Color(0xff191a1d)); val quiet = hex(j.text("quiet"), Color(0xff5c5f66)); val line = hex(j.text("line"), Color(0xffe0dfda))
    val accent = hex(j.text("accent"), Color(0xff5550d6)); val onAccent = hex(j.text("onAccent"), Color.White)
    val danger = hex(j.text("danger")); val warning = hex(j.text("warning")); val positive = hex(j.text("positive"))
    /** The side bar of a tablet has colours of its own in a theme. */
    val side = hex(j.text("side"), ground); val sideInk = hex(j.text("sideInk"), ink); val sideOn = if (dark) sideInk.copy(alpha = .12f) else if (panel != side) panel else accent.copy(alpha = .14f)
    val corner = j.num("corner", 8.0).toFloat(); val control = j.num("control", 6.0).toFloat(); val border = j.num("border").toFloat()
    val shadow = j.num("shadow").toFloat(); val hardShadow = j.num("hardShadow").toFloat(); val panels = j.text("panels"); val titles = j.text("titles")
    val scale = j.num("scale", 1.0).toFloat(); val space = j.num("space", 1.0).toFloat(); val back = j.obj("back"); val art = j.obj("art")
    val font = family(j.text("font")); val headingFont = family(j.text("headingFont")); val heading = FontWeight(j.num("heading", 700.0).toInt().coerceIn(400, 800)); val body = FontWeight(j.num("body", 400.0).toInt().coerceIn(400, 600))
    /** A little rounder than on the web: what a finger touches is larger. */
    val shape = RoundedCornerShape((if (corner == 0f) 0f else corner + 8).dp)
    /** Buttons and choices: round, or square where the theme is. */
    val pill: androidx.compose.ui.graphics.Shape = if (control == 0f) androidx.compose.ui.graphics.RectangleShape else androidx.compose.foundation.shape.CircleShape
    val controlShape = RoundedCornerShape((if (control == 0f) 0f else control + 8).dp)
    private fun family(n: String): FontFamily = when (n) { "serif", "editorial" -> FontFamily.Serif; "mono", "typewriter", "geneva" -> FontFamily.Monospace; else -> own[n] ?: FontFamily.SansSerif }
    private companion object {
        /** The ones Nexus brings, at two weights (Artwork/type.py). */
        fun pair(plain: Int, bold: Int) = FontFamily(androidx.compose.ui.text.font.Font(plain, FontWeight.Normal), androidx.compose.ui.text.font.Font(bold, FontWeight.Bold))
        val own = mapOf("pixel" to pair(app.nexus.student.R.font.nexus_pixel, app.nexus.student.R.font.nexus_pixel_bold), "display" to pair(app.nexus.student.R.font.nexus_display, app.nexus.student.R.font.nexus_display_bold),
            "tech" to pair(app.nexus.student.R.font.nexus_tech, app.nexus.student.R.font.nexus_tech_bold), "soft" to pair(app.nexus.student.R.font.nexus_soft, app.nexus.student.R.font.nexus_soft_bold), "story" to pair(app.nexus.student.R.font.nexus_story, app.nexus.student.R.font.nexus_story_bold))
    }
}
val LocalLook = staticCompositionLocalOf { Look(J(org.json.JSONObject())) }

@Composable fun NexusTheme(look: Look, content: @Composable () -> Unit) {
    val base = if (look.dark) darkColorScheme() else lightColorScheme()
    val c = base.copy(primary = look.accent, onPrimary = look.onAccent, primaryContainer = look.raised, onPrimaryContainer = look.ink, secondary = look.accent, onSecondary = look.onAccent, secondaryContainer = look.accent.copy(alpha = .16f), onSecondaryContainer = look.ink,
        tertiary = look.accent, onTertiary = look.onAccent, tertiaryContainer = look.raised, onTertiaryContainer = look.ink, background = look.ground, onBackground = look.ink, surface = look.ground, onSurface = look.ink, surfaceVariant = look.raised, onSurfaceVariant = look.quiet, surfaceTint = look.accent,
        surfaceContainerLowest = look.ground, surfaceContainerLow = look.panel, surfaceContainer = look.panel, surfaceContainerHigh = look.panel, surfaceContainerHighest = look.raised, surfaceBright = look.panel, surfaceDim = look.ground, inverseSurface = look.ink, inverseOnSurface = look.ground, inversePrimary = look.accent,
        error = look.danger, onError = look.ground, outline = look.quiet, outlineVariant = look.line)
    // The steps every Nexus has (DESIGN.md, section 4), not Material's, whose headings are as large as a poster and whose small text is spaced out.
    val m = Typography(); fun TextStyle.at(size: Float, line: Float, w: FontWeight = FontWeight.Normal, close: Float = 0f) = copy(fontSize = size.sp, lineHeight = line.sp, fontWeight = w, letterSpacing = close.sp)
    val t = m.copy(displayLarge = m.displayLarge.at(48f, 54f), displayMedium = m.displayMedium.at(40f, 46f), displaySmall = m.displaySmall.at(32f, 36f), headlineLarge = m.headlineLarge.at(28f, 33f, close = -.3f), headlineMedium = m.headlineMedium.at(24f, 29f, close = -.2f), headlineSmall = m.headlineSmall.at(20f, 25f, close = -.1f),
        titleLarge = m.titleLarge.at(19f, 25f), titleMedium = m.titleMedium.at(16f, 22f), titleSmall = m.titleSmall.at(14f, 20f, FontWeight.SemiBold), bodyLarge = m.bodyLarge.at(16f, 22f), bodyMedium = m.bodyMedium.at(14f, 19f), bodySmall = m.bodySmall.at(12.5f, 17f), labelLarge = m.labelLarge.at(14f, 19f, FontWeight.Medium), labelMedium = m.labelMedium.at(12.5f, 16f, FontWeight.Medium), labelSmall = m.labelSmall.at(11f, 15f, FontWeight.Medium))
    fun TextStyle.of(heading: Boolean = false) = copy(fontFamily = if (heading) look.headingFont else look.font, fontWeight = if (heading) look.heading else if (fontWeight == FontWeight.Normal) look.body else fontWeight)
    val type = Typography(displayLarge = t.displayLarge.of(true), displayMedium = t.displayMedium.of(true), displaySmall = t.displaySmall.of(true), headlineLarge = t.headlineLarge.of(true), headlineMedium = t.headlineMedium.of(true), headlineSmall = t.headlineSmall.of(true),
        titleLarge = t.titleLarge.of(true), titleMedium = t.titleMedium.of(true), titleSmall = t.titleSmall.of(), bodyLarge = t.bodyLarge.of().copy(letterSpacing = 0.sp), bodyMedium = t.bodyMedium.of().copy(letterSpacing = 0.sp), bodySmall = t.bodySmall.of().copy(letterSpacing = 0.sp), labelLarge = t.labelLarge.of(), labelMedium = t.labelMedium.of(), labelSmall = t.labelSmall.of())
    val d = LocalDensity.current
    MaterialTheme(c, typography = type, shapes = MaterialTheme.shapes.copy(small = look.controlShape, medium = look.controlShape)) {
        CompositionLocalProvider(LocalLook provides look, LocalContentColor provides look.ink, LocalDensity provides Density(d.density, d.fontScale * look.scale), content = content)
    }
}

/** A surface in the manner of the theme: a card, a ruled sheet, a window with an edge. */
fun Modifier.panel(look: Look, color: Color = look.panel): Modifier {
    val s = look.shape
    var m = this
    if (look.hardShadow > 0) m = m.drawBehind { val o = s.createOutline(size, layoutDirection, this); translate(look.hardShadow.dp.toPx(), look.hardShadow.dp.toPx()) { drawOutline(o, look.ink) } }
    else if (look.shadow > 0) m = m.shadow((look.shadow / 6).coerceIn(1f, 3f).dp, s, ambientColor = Color.Black.copy(alpha = .5f), spotColor = Color.Black.copy(alpha = .5f))
    if (look.panels == "rule") return m.background(color, s).drawBehind { drawLine(look.ink, Offset.Zero, Offset(size.width, 0f), 1.5.dp.toPx()) }
    m = m.background(color, s)
    return m.border(BorderStroke(1.dp, if (look.panels == "window" || look.hardShadow > 0) look.ink.copy(alpha = .7f) else look.line), s)
}
fun Look.title(s: String) = when (titles) { "uppercase" -> s.uppercase(); "command" -> "> $s"; else -> s }
