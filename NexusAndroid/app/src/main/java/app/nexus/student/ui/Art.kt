package app.nexus.student.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.graphics.drawable.AnimatedImageDrawable
import android.media.MediaPlayer
import android.os.PowerManager
import android.provider.Settings
import android.util.Base64
import android.util.LruCache
import android.view.Surface
import android.view.TextureView
import android.widget.ImageView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.BiasAlignment
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleResumeEffect
import app.nexus.student.core.Core
import app.nexus.student.core.J
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Still pictures, decoded once at the size they are drawn at, at most 24 MB of them. */
private object Pictures {
    val cache = object : LruCache<String, ImageBitmap>(24 * 1024) { override fun sizeOf(k: String, v: ImageBitmap) = v.width * v.height * 4 / 1024 }
    fun asset(c: android.content.Context, name: String, width: Int): ImageBitmap? = try {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(c.assets, name)) { d, i, _ -> d.allocator = ImageDecoder.ALLOCATOR_HARDWARE; val n = i.size.width / width; if (n > 1) d.setTargetSampleSize(n) }.asImageBitmap()
    } catch (_: Exception) { null }
    fun data(url: String, width: Int): ImageBitmap? {
        val b = Base64.decode(url.substringAfter("base64,"), Base64.DEFAULT); val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }; BitmapFactory.decodeByteArray(b, 0, b.size, o)
        return BitmapFactory.decodeByteArray(b, 0, b.size, BitmapFactory.Options().apply { inSampleSize = (o.outWidth / width).coerceAtLeast(1); inPreferredConfig = Bitmap.Config.RGB_565 })?.asImageBitmap()
    }
}

/** A picture as the core names it: a piece of the library, a small pixel scene, one of the student's own, or the course's colour drawn. [moves]: only where one picture leads the screen. */
@Composable fun Art(a: J?, modifier: Modifier = Modifier, moves: Boolean = false, wide: Boolean = false, width: Int = 800) {
    val c = LocalContext.current; val kind = a?.text("kind") ?: "drawn"; val file = a?.text("file") ?: ""; val id = a?.text("id") ?: ""; val color = hex(a?.text("color"), LocalLook.current.accent)
    val key = "$kind/$file$id/$wide/$width"
    // Another picture starts anew: what was here before must not stay.
    val still by key(key) { produceState(Pictures.cache.get(key), key) {
        if (value == null) value = withContext(Dispatchers.IO) { when (kind) {
            "art" -> Pictures.asset(c, if (wide) "$file-wide.avif" else "$file-still.avif", width)
            "scene" -> Pictures.asset(c, "$file.png", width)
            "picture" -> runCatching { Pictures.data(Core.now(c, "picture", "id" to id).text("data"), width) }.getOrNull()
            else -> null
        } }?.also { Pictures.cache.put(key, it) }
    } }
    val x = (a?.num("x", 50.0) ?: 50.0).toFloat(); val y = (a?.num("y", 50.0) ?: 50.0).toFloat(); val zoom = (a?.num("zoom", 1.0) ?: 1.0).toFloat()
    Box(modifier.clipToBounds().background(color).clearAndSetSemantics {}) {
        val b = still
        if (b == null) { if (kind == "drawn") Box(Modifier.fillMaxSize().drawBehind { for (i in 0..6) { val h = size.height * (.12f + .14f * i); val p = Path().apply { moveTo(0f, h); cubicTo(size.width * .33f, h - size.height * .28f, size.width * .66f, h + size.height * .28f, size.width, h) }; drawPath(p, Color.White.copy(alpha = .22f), style = Stroke(1.5.dp.toPx())) } }) }
        else Image(b, null, Modifier.fillMaxSize().graphicsLayer { scaleX = zoom; scaleY = zoom; transformOrigin = TransformOrigin(x / 100, y / 100) }, BiasAlignment(x / 50 - 1, y / 50 - 1), ContentScale.Crop, filterQuality = if (a?.flag("pixel") == true && kind == "scene") FilterQuality.None else FilterQuality.Medium)
        if (moves && b != null && Films.looked >= 0 && mayMove(c)) when (kind) { "art" -> Film("$file.mp4"); "scene" -> Pixels("$file.gif") }
    }
}
fun mayMove(c: android.content.Context, pictures: Boolean = true) = Settings.Global.getFloat(c.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0 && !c.getSystemService(PowerManager::class.java).isPowerSaveMode && (!pictures || prefs(c).getBoolean("moving", true))
fun prefs(c: android.content.Context): android.content.SharedPreferences = c.getSharedPreferences("look", android.content.Context.MODE_PRIVATE)

/** Every film holds a decoder of the device. At most four play at a time, whichever came on the screen first; the others stand still until one leaves. */
object Films { var looked by mutableIntStateOf(0); var playing by mutableIntStateOf(0); const val MOST = 4 }
/** Plays a loop from the package with the device's own decoder, only while the screen is in front and the picture can be seen on it. */
@Composable private fun Film(name: String) {
    var front by remember { mutableStateOf(false) }
    LifecycleResumeEffect(name) { front = true; onPauseOrDispose { front = false } }
    // A page that is not a lazy list keeps what was scrolled away. It gives its place to one that is seen.
    var seen by remember { mutableStateOf(false) }; Box(Modifier.fillMaxSize().onGloballyPositioned { val b = it.boundsInWindow(); val now = b.width > 0f && b.height > 0f; if (now != seen) seen = now }); val plays = front && seen
    var has by remember { mutableStateOf(false) }; val free = Films.playing < Films.MOST
    DisposableEffect(plays, free || has) { if (plays && !has && Films.playing < Films.MOST) { Films.playing++; has = true } else if (!plays && has) { Films.playing--; has = false }; onDispose {} }
    DisposableEffect(Unit) { onDispose { if (has) { Films.playing--; has = false } } }
    if (plays && has) AndroidView(modifier = Modifier.fillMaxSize(), factory = { c ->
        TextureView(c).apply {
            isOpaque = false; alpha = 0f
            surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                var p: MediaPlayer? = null
                fun fit(w: Int, h: Int, vw: Int, vh: Int) { if (vw == 0 || vh == 0) return; val s = maxOf(w.toFloat() / vw, h.toFloat() / vh); setTransform(Matrix().apply { setScale(vw * s / w, vh * s / h, w / 2f, h / 2f) }) }
                override fun onSurfaceTextureAvailable(t: SurfaceTexture, w: Int, h: Int) {
                    p = runCatching { MediaPlayer().apply {
                        c.assets.openFd(name).use { setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                        setSurface(Surface(t)); setVolume(0f, 0f); isLooping = true
                        setOnVideoSizeChangedListener { _, vw, vh -> fit(width, height, vw, vh) }
                        setOnInfoListener { _, what, _ -> if (what == MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START) animate().alpha(1f).setDuration(200); false }
                        setOnPreparedListener { it.start() }; setOnErrorListener { _, _, _ -> alpha = 0f; true }; prepareAsync()
                    } }.getOrNull()
                }
                override fun onSurfaceTextureSizeChanged(t: SurfaceTexture, w: Int, h: Int) { p?.let { fit(w, h, it.videoWidth, it.videoHeight) } }
                override fun onSurfaceTextureDestroyed(t: SurfaceTexture): Boolean { p?.release(); p = null; return true }
                override fun onSurfaceTextureUpdated(t: SurfaceTexture) {}
            }
        }
    })
}
@Composable private fun Pixels(name: String) {
    val c = LocalContext.current; var front by remember { mutableStateOf(false) }
    LifecycleResumeEffect(name) { front = true; onPauseOrDispose { front = false } }
    val d by produceState<AnimatedImageDrawable?>(null, name) { value = withContext(Dispatchers.IO) { runCatching { ImageDecoder.decodeDrawable(ImageDecoder.createSource(c.assets, name)) as? AnimatedImageDrawable }.getOrNull()?.apply { repeatCount = AnimatedImageDrawable.REPEAT_INFINITE; isFilterBitmap = false } } }
    d?.let { g -> AndroidView(modifier = Modifier.fillMaxSize(), factory = { ImageView(it).apply { scaleType = ImageView.ScaleType.CENTER_CROP } }, update = { v -> if (v.drawable !== g) v.setImageDrawable(g); if (front) g.start() else g.stop() }, onRelease = { g.stop() }) }
}

/** What stands behind the pages: a colour, a gradient, a picture at the strength the student chose. */
@Composable fun Ground(look: Look, modifier: Modifier = Modifier) {
    Box(modifier.background(look.ground)) {
        val b = look.back ?: return@Box; val o = b.num("opacity", .2).toFloat()
        when {
            b.obj("art") != null -> Art(b.obj("art"), Modifier.fillMaxSize().graphicsLayer { alpha = o; if (b.num("blur") > 0) renderEffect = BlurEffect(b.num("blur").toFloat() * 2, b.num("blur").toFloat() * 2) }, wide = true, width = 900)
            b.text("kind") == "gradient" -> Box(Modifier.fillMaxSize().graphicsLayer { alpha = o }.background(Brush.linearGradient(listOf(hex(b.text("color")), hex(b.text("color2"))))))
            else -> Box(Modifier.fillMaxSize().graphicsLayer { alpha = o }.background(hex(b.text("color"), Color.Transparent)))
        }
    }
}
