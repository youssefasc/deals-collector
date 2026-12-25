package eg.orood.app

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.net.Uri
import android.util.LruCache
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.*
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.onVisibilityChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.selects.onTimeout
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Dispatcher
import okhttp3.Request
import okhttp3.Response
import java.io.File
import java.io.IOException
import java.util.Calendar
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

fun hex(c: Int) = Color(0xff000000.toInt() or c)
val Bg = hex(0xf4f5f8); val Ink = hex(0x14161c); val Mute = hex(0x6b7280); val Line = hex(0xe8eaf0); val Brand = hex(0xff6a2b); val Deep = hex(0xe8501a); val Dark = hex(0x111827); val Rust = hex(0xc2410c); val Peach = hex(0xfff0e8); val Green = hex(0x0b7a43); val Mint = hex(0xe7f6ee); val Red = hex(0xb42318); val Rose = hex(0xfdecea); val Hair = hex(0xeef1f5)
val Cairo = FontFamily(Font(R.font.cairo_medium, FontWeight.Medium), Font(R.font.cairo_bold, FontWeight.Bold), Font(R.font.cairo_extrabold, FontWeight.ExtraBold), Font(R.font.cairo_black, FontWeight.Black))
val M = FontWeight.Medium; val B = FontWeight.Bold; val X = FontWeight.ExtraBold; val K = FontWeight.Black
fun ty(s: Double, w: FontWeight = B, c: Color = Ink) = TextStyle(fontFamily = Cairo, fontSize = s.sp, fontWeight = w, color = c)
/** اتجاه السطر من أول حرف حقيقي: علامات زي 🆕 و ℹ️ النظام بيعتبرها إنجليزي فكانت بتقلب السطر العربي */
fun dirOf(t: String): TextDirection { for (c in t) { if (c in '\u0590'..'\u08ff' || c in '\ufb50'..'\ufefc') return TextDirection.Rtl; if (c < '\u0250' && c.isLetter()) return TextDirection.Ltr }; return TextDirection.Content }
/** بيصغر الكلام شوية لو المكان ضيق بدل ما يتقص */
@Composable fun Fit(t: String, s: Double, w: FontWeight = B, c: Color = Ink, m: Modifier = Modifier, lines: Int = 1, min: Int = 1, center: Boolean = false) = BasicText(t, m, ty(s, w, c).copy(textDirection = dirOf(t), textAlign = if (center) TextAlign.Center else if (LocalLayoutDirection.current == LayoutDirection.Rtl) TextAlign.Right else TextAlign.Left), maxLines = lines, minLines = min, overflow = TextOverflow.Ellipsis, autoSize = TextAutoSize.StepBased((s * 0.72).sp, s.sp, 0.5.sp))
@Composable fun Tx(t: String, s: Double = 14.0, w: FontWeight = B, c: Color = Ink, m: Modifier = Modifier, lines: Int = Int.MAX_VALUE, min: Int = 1, center: Boolean = false, strike: Boolean = false) =
    Text(t, m, style = ty(s, w, c).copy(textDirection = dirOf(t)), maxLines = lines, minLines = min, overflow = TextOverflow.Ellipsis, textAlign = if (center) TextAlign.Center else if (LocalLayoutDirection.current == LayoutDirection.Rtl) TextAlign.Right else TextAlign.Left, textDecoration = if (strike) TextDecoration.LineThrough else null)
fun Modifier.press(label: String? = null, on: Boolean = true, long: (() -> Unit)? = null, f: () -> Unit): Modifier = composed {
    val i = remember { MutableInteractionSource() }; val p by i.collectIsPressedAsState(); val s by animateFloatAsState(if (p) 0.97f else 1f, label = "")
    scale(s).combinedClickable(i, null, on, onLongClick = long, onClick = f).then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
}
fun Modifier.box(r: Int = 18, bg: Color = Color.White, line: Color? = Hair, w: Double = 1.0) = clip(RoundedCornerShape(r.dp)).background(bg).then(if (line != null) Modifier.border(w.dp, line, RoundedCornerShape(r.dp)) else Modifier)
@Composable fun Ic(i: ImageVector, s: Int = 20, c: Color = Ink, m: Modifier = Modifier) = Icon(i, null, m.size(s.dp), c)
@Composable fun Chev(c: Color = hex(0x9ca3af), s: Int = 18) = Ic(Icons.AutoMirrored.Outlined.KeyboardArrowRight, s, c)
@Composable fun Rule(c: Color = hex(0xf2f3f5)) = Box(Modifier.fillMaxWidth().height(1.dp).background(c))
fun openUrl(u: String) { runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.onFailure { app.say("تعذر فتح الرابط") } }
fun share(p: Product) { ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, p.title + "\n" + API.SITE + "/#/p/" + API.enc(p.id)), "مشاركة").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }

/** الصور من المتجر مباشرة بنسخة صغيرة، وقص الأبيض على الموبايل — نفس نسخة الآيفون */
object ImageStore {
    private val mem = object : LruCache<String, Bitmap>((Runtime.getRuntime().maxMemory() / 6).toInt()) { override fun sizeOf(k: String, b: Bitmap) = b.allocationByteCount }
    // طابور لوحده للصور، عشان صورة تقيلة متعطلش باقي الصور ولا بيانات التطبيق
    private val http by lazy { API.http.newBuilder().dispatcher(Dispatcher().apply { maxRequests = 48; maxRequestsPerHost = 12 }).connectTimeout(12, TimeUnit.SECONDS).readTimeout(30, TimeUnit.SECONDS).callTimeout(180, TimeUnit.SECONDS).build() }
    private val dir by lazy { File(ctx.cacheDir, "img").apply { mkdirs() } }
    fun small(u: String, px: Int): String { val h = Uri.parse(u).host ?: return u; val q = if ('?' in u) "&" else "?"
        return when { h == "talabat.dhmedia.io" || h == "images.deliveryhero.io" || h.endsWith("spinneys-egypt.com") || h.endsWith("hyperone.com.eg") -> u + q + "width=$px"; h == "cdn.mafrservices.com" -> u + q + "im=Resize=$px"; h == "f.nooncdn.com" -> u.replace("width=400", "width=$px"); else -> u } }
    private fun key(u: String, px: Int) = "$px|$u"
    fun cached(u: String, px: Int): Bitmap? = mem.get(key(u, px))
    suspend fun load(u: String, px: Int, trim: Boolean = true): Bitmap? = cached(u, px) ?: withContext(Dispatchers.IO) {
        val k = key(u, px); val f = File(dir, java.util.UUID.nameUUIDFromBytes(k.toByteArray()).toString())
        if (f.exists()) BitmapFactory.decodeFile(f.path)?.let { f.setLastModified(System.currentTimeMillis()); mem.put(k, it); return@withContext it }
        val b = race(u.replaceFirst(Regex("^http://"), "https://"), px, trim) ?: return@withContext null
        mem.put(k, b); runCatching { val t = File(dir, f.name + ".t" + System.nanoTime()); t.outputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 88, it) }; if (!t.renameTo(f)) t.delete() }; b
    }
    private class R(val b: Bitmap?, val heavy: Boolean = false)
    /** المتجر الأول. لو رفض، أو اتأخر ٥ ثواني، أو طلع باعت صورة أكبر من ميجا ونص، بنجرب النسخ الخفيفة معاه واللي يوصل الأول يكسب.
     *  الصورة التقيلة بتستنى: مبننزلهاش غير لو كل الباقي فشل، فمنضيعش باقة المستخدم ولا رامات الموبايل */
    @OptIn(ExperimentalCoroutinesApi::class)
    private suspend fun race(u: String, px: Int, trim: Boolean): Bitmap? = coroutineScope {
        val ch = Channel<R>(Channel.UNLIMITED); var left = 0; val alone = CompletableDeferred<Unit>(); val s = small(u, px)
        fun go(x: String) { left++; launch { ch.send(R(fetch(x, px, trim) { if (!x.startsWith(LIGHT)) { ch.send(R(null, true)); withTimeoutOrNull(9000) { alone.await() } } })) } }
        go(s); var extra = false
        while (left > 0) {
            val r: R? = if (extra) ch.receive() else select { ch.onReceive { it }; onTimeout(5000) { null } }
            if (r != null && !r.heavy) { left--; if (r.b != null) { coroutineContext.cancelChildren(); return@coroutineScope r.b } }
            if (!extra) { extra = true; go(LIGHT + "?w=$px&h=$px&fit=contain&we&output=webp&q=80&url=" + API.enc(u.removePrefix("https://"))); if (s != u) go(u) }
            else if (r != null && !r.heavy) alone.complete(Unit)
        }
        null
    }
    private const val LIGHT = "https://wsrv.nl/"
    private const val BIG = 1_500_000L
    private val decoding = Semaphore(3)      // ٣ صور بس تتفك مع بعض، عشان رامات الموبايلات الضعيفة
    private suspend fun fetch(u: String, px: Int, trim: Boolean, heavy: suspend () -> Unit): Bitmap? {
        val call = runCatching { http.newCall(Request.Builder().url(u).header("Accept", "image/webp,image/png,image/jpeg").build()) }.getOrNull() ?: return null
        val r = suspendCancellableCoroutine<Response?> { c ->
            c.invokeOnCancellation { call.cancel() }       // الصورة خرجت من الشاشة: منضيعش باقة المستخدم
            call.enqueue(object : Callback { override fun onFailure(call: Call, e: IOException) { if (c.isActive) c.resume(null) }
                override fun onResponse(call: Call, response: Response) { c.resume(response) { _, x, _ -> x.close() } } })
        } ?: return null
        return r.use { x -> if (!x.isSuccessful) return null; if ((x.body?.contentLength() ?: 0) > BIG) heavy()
            val d = coroutineScope { val j = async(Dispatchers.IO) { runCatching { x.body?.bytes() }.getOrNull() }; try { j.await() } catch (e: CancellationException) { call.cancel(); throw e } } ?: return null
            decoding.withPermit { runCatching { decode(d, px, trim) }.getOrNull() } }
    }
    /** الكاش ميزيدش عن ٢٠٠ ميجا: بنشيل الأقدم استخداماً */
    fun tidy() { runCatching { var n = 0L; dir.listFiles()?.sortedByDescending { it.lastModified() }?.forEach { n += it.length(); if (n > 200L shl 20) it.delete() } } }
    fun decode(d: ByteArray, px: Int, trim: Boolean): Bitmap? {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }; BitmapFactory.decodeByteArray(d, 0, d.size, o); if (o.outWidth <= 0) return null
        var n = 1; while (maxOf(o.outWidth, o.outHeight) / (n * 2) >= px) n *= 2
        val src = BitmapFactory.decodeByteArray(d, 0, d.size, BitmapFactory.Options().apply { inSampleSize = n }) ?: return null
        val k = minOf(1f, px / maxOf(src.width, src.height).toFloat()); val w = maxOf(1, (src.width * k).toInt()); val h = maxOf(1, (src.height * k).toInt())
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888); Canvas(out).apply { drawColor(-1); drawBitmap(src, null, android.graphics.Rect(0, 0, w, h), Paint(Paint.FILTER_BITMAP_FLAG)) }
        if (!trim) return out
        val p = IntArray(w * h); out.getPixels(p, 0, w, 0, 0, w, h)
        fun ink(x: Int, y: Int): Boolean { val c = p[y * w + x]; return (c shr 16 and 255) < 243 || (c shr 8 and 255) < 243 || (c and 255) < 243 }
        fun row(y: Int): Boolean { var c = 0; for (x in 0 until w step 2) if (ink(x, y) && ++c > 1) return true; return false }
        fun col(x: Int): Boolean { var c = 0; for (y in 0 until h step 2) if (ink(x, y) && ++c > 1) return true; return false }
        val t = (0 until h).firstOrNull(::row) ?: return out; val b = (h - 1 downTo 0).first(::row); val l = (0 until w).firstOrNull(::col) ?: return out; val r = (w - 1 downTo 0).first(::col)
        if (b - t <= h / 12 || r - l <= w / 12) return out
        val x0 = maxOf(0, l - 4); val y0 = maxOf(0, t - 4); return Bitmap.createBitmap(out, x0, y0, minOf(w, r + 5) - x0, minOf(h, b + 5) - y0)
    }
}
@Composable fun Pic(url: String?, m: Modifier = Modifier, px: Int = 400, trim: Boolean = true, hold: String = "📦", size: Int = 40) {
    var img by remember { mutableStateOf(url?.let { ImageStore.cached(it, px) }) }; var shown by remember { mutableStateOf(if (img != null) url else null) }; var dead by remember(url) { mutableStateOf(false) }
    LaunchedEffect(url, if (dead) app.tick else 0) {
        if (url == null || !url.startsWith("http")) { dead = true; return@LaunchedEffect }; if (shown == url && img != null) return@LaunchedEffect
        for (w in longArrayOf(0, 2000, 6000)) { if (w > 0) delay(w); val i = ImageStore.load(url, px, trim); if (i != null) { img = i; shown = url; dead = false; return@LaunchedEffect } }
        dead = true
    }
    Box(m, Alignment.Center) { val i = img
        if (i != null) Image(remember(i) { i.asImageBitmap() }, null, Modifier.fillMaxSize(), contentScale = ContentScale.Fit) else if (dead) Text(hold, fontSize = size.sp, modifier = Modifier.alpha2(0.35f)) else Box(Modifier.fillMaxSize().padding((size * 0.4).dp).clip(RoundedCornerShape(12.dp)).background(Bg)) }
}
fun Modifier.alpha2(a: Float) = this.then(Modifier.graphicsLayer(alpha = a))
/** اللوجوهات بتظهر عشرات المرات في الشاشة: بنقرا كل واحد مرة واحدة بس */
private val bits = HashMap<Int, ImageBitmap>()
@Composable fun Res(r: Int, m: Modifier) = Image(remember(r) { bits.getOrPut(r) { BitmapFactory.decodeResource(ctx.resources, r).asImageBitmap() } }, null, m)
private val logos = mapOf("breadfast" to R.drawable.store_breadfast, "carrefour" to R.drawable.store_carrefour, "noon_minutes" to R.drawable.store_noon_minutes, "spinneys" to R.drawable.store_spinneys, "talabat" to R.drawable.store_talabat, "hyperone" to R.drawable.store_hyperone)
@Composable fun StoreLogo(s: Store, size: Int) { val r = if (s.logo == null) logos[s.id] else null; val m = Modifier.size(size.dp).clip(RoundedCornerShape((size * 0.28).dp)); if (r != null) Res(r, m) else Pic(s.logo ?: "https://www.google.com/s2/favicons?domain=${s.domain}&sz=128", m, 128, false, "🏪", size / 2) }
fun storeBg(k: String) = hex(AppState.colors[k]?.first ?: 0xf3f4f6); fun storeFg(k: String) = hex(AppState.colors[k]?.second ?: 0x4b5563)
@Composable fun StoreTag(id: String, size: Double = 11.0) { val s = app.store(id); Row(Modifier.clip(CircleShape).background(storeBg(id)).padding(start = 3.dp, end = 9.dp, top = 2.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) { Box(Modifier.clip(CircleShape).background(Color.White)) { StoreLogo(s, size.toInt() + 6) }; Tx(s.name, size, X, storeFg(id), lines = 1) } }

@Composable fun HeadBg(m: Modifier) = Box(m.background(hex(0xf6f4ef)).drawBehind { drawRect(Brush.radialGradient(0f to hex(0xfbdfd3), 0.38f to hex(0xfae8df), 0.78f to hex(0xf6f4ef), center = Offset(0f, size.height * 0.2f), radius = size.width * 1.2f)); drawRect(Brush.verticalGradient(0.62f to Bg.copy(alpha = 0f), 1f to Bg)) })
@Composable fun Head(b: String, sub: String) { Column { Tx(b, 24.0, K, Deep); Tx(sub, 13.0, M, Mute) } }
@Composable fun Empty(icon: String, t: String, btn: String? = null, f: () -> Unit = {}) { Column(Modifier.fillMaxWidth().padding(vertical = 50.dp, horizontal = 24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) { Text(icon, fontSize = 44.sp); Tx(t, 15.0, c = Mute, center = true); if (btn != null) Box(Modifier.press(f = f).clip(CircleShape).background(Color.White).border(1.dp, Line, CircleShape).padding(horizontal = 18.dp).heightIn(min = 44.dp), Alignment.Center) { Tx(btn, 14.0, X, Brand) } } }
@Composable fun BigButton(t: String, busy: Boolean = false, c: Color = Deep, icon: ImageVector? = null, m: Modifier = Modifier, f: () -> Unit) { Row(m.fillMaxWidth().press(on = !busy, f = f).clip(RoundedCornerShape(15.dp)).background(c).height(54.dp), Arrangement.spacedBy(9.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { if (busy) CircularProgressIndicator(Modifier.size(20.dp), Color.White, 2.dp) else if (icon != null) Ic(icon, 20, Color.White); Tx(t, 17.0, K, Color.White) } }
@Composable fun ErrorLine(t: String?) { if (t != null) Box(Modifier.fillMaxWidth().box(12, Rose, null).padding(12.dp)) { Tx(t, 13.5, X, Red) } }
@Composable fun Chip(t: String, on: Boolean, icon: (@Composable () -> Unit)? = null, f: () -> Unit) { Row(Modifier.press(f = f).clip(CircleShape).background(if (on) Ink else Color.White).border(1.dp, if (on) Ink else hex(0xe3e6ec), CircleShape).padding(horizontal = 13.dp).height(40.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { icon?.invoke(); Tx(t, 13.0, X, if (on) Color.White else Ink, lines = 1) } }
@Composable fun ChipRow(c: @Composable RowScope.() -> Unit) = Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(7.dp), content = c)
@Composable fun StoreChips(store: String, only: Set<String>? = null, set: (String) -> Unit) = ChipRow { Chip("كل المتاجر", store.isEmpty(), { Text("🛒") }) { set("") }; app.liveStores.filter { only == null || it.id in only }.forEach { s -> Chip(s.name, store == s.id, { StoreLogo(s, 20) }) { set(s.id) } } }
@Composable fun SortMenu(sort: String, opts: List<Pair<String, String>>, m: Modifier = Modifier, set: (String) -> Unit) { var o by remember { mutableStateOf(false) }
    Box(m) { Row(Modifier.fillMaxWidth().press("ترتيب حسب") { o = true }.box(12, line = Line).padding(horizontal = 12.dp).height(44.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Ic(Icons.Outlined.SwapVert, 18, Mute); Fit(opts.firstOrNull { it.first == sort }?.second ?: "ترتيب", 14.0, m = Modifier.weight(1f)); Ic(Icons.Outlined.KeyboardArrowDown, 18, Mute) }
        DropdownMenu(o, { o = false }, containerColor = Color.White) { opts.forEach { (k, t) -> DropdownMenuItem({ Tx(t, 14.0, if (k == sort) K else B, if (k == sort) Deep else Ink) }, { set(k); o = false }) } } } }
@Composable fun Skeleton(h: Int = 300, m: Modifier = Modifier) { val t = rememberInfinite(); Box(m.fillMaxWidth().height(h.dp).clip(RoundedCornerShape(20.dp)).background(Color.White).drawBehind { val x = size.width * (t * 2 - 0.5f); drawRect(Brush.horizontalGradient(listOf(Color.Transparent, hex(0xeef0f4), Color.Transparent), x - size.width / 2, x + size.width / 2)) }) }
@Composable private fun rememberInfinite(): Float { val i = androidx.compose.animation.core.rememberInfiniteTransition(label = ""); val v by i.animateFloat(0f, 1f, androidx.compose.animation.core.infiniteRepeatable(androidx.compose.animation.core.tween(1200)), label = ""); return v }
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun Refresh(f: suspend () -> Unit, c: @Composable BoxScope.() -> Unit) { var on by remember { mutableStateOf(false) }; PullToRefreshBox(on, { main.launch { on = true; try { f() } finally { on = false } } }, Modifier.fillMaxSize(), content = c) }
/** مكان الشريط اللي تحت، ومعاه زراير النظام (بتفرق من موبايل للتاني) */
@Composable fun bar() = 80.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
/** لما الصفحة تطلع لفوق، المحتوى ميتداخلش مع الساعة والبطارية */
@Composable fun TopShade(st: LazyListState) { val on by remember { derivedStateOf { st.firstVisibleItemIndex > 0 || st.firstVisibleItemScrollOffset > 24 } }; if (on) Box(Modifier.fillMaxWidth().background(Bg.copy(alpha = .94f)).statusBarsPadding()) }

// ───── الكارت
@OptIn(ExperimentalLayoutApi::class)
@Composable fun Card(p: Product, m: Modifier = Modifier, fill: Boolean = false) {
    // أسعار باقي المتاجر بنطلبها للكروت اللي باينة بس، زي الآيفون
    var seen by remember(p.id) { mutableStateOf(false) }; if (seen) LaunchedEffect(p.id) { app.loadGroup(p.id) }
    // كل كارت بيتابع اللي يخصه هو بس: لما رد منتج يوصل، باقي الكروت مبتترسمش من جديد
    val on by remember(p.id) { derivedStateOf { app.isFav(p.id) } }; val pic by remember(p) { derivedStateOf { app.picture(p) } }; val sure by remember(p.store) { derivedStateOf { app.checked[p.store] } }; val pack = remember(p.title) { sizeOf(p.title) }; val unit = remember(p.title, p.price) { unitPrice(p.title, p.price) }
    var menu by remember { mutableStateOf(false) }; val hap = LocalHapticFeedback.current
    Column(m.then(if (fill) Modifier.fillMaxHeight() else Modifier).onVisibilityChanged(minFractionVisible = 0.05f) { if (it) seen = true }.press(long = { hap.performHapticFeedback(HapticFeedbackType.LongPress); menu = true }) { app.go(Route.Item(p.id, p)) }.box(20).drawBehind { drawRect(storeFg(p.store), Offset(0f, size.height - 3.dp.toPx()), androidx.compose.ui.geometry.Size(size.width, 3.dp.toPx())) }) {
        Box(Modifier.padding(start = 6.dp, end = 6.dp, top = 6.dp).fillMaxWidth().aspectRatio(1f)) {
            Pic(pic, Modifier.fillMaxSize().padding(8.dp))
            if (p.pct > 0) Box(Modifier.align(Alignment.TopStart).padding(6.dp).clip(CircleShape).background(Dark).padding(horizontal = 9.dp, vertical = 1.dp)) { Tx("\u200E-${p.pct}%", 12.0, K, Color.White) }
            pack?.let { z -> Box(Modifier.align(Alignment.BottomEnd).padding(4.dp).clip(RoundedCornerShape(8.dp)).background(Dark.copy(alpha = .82f)).padding(horizontal = 8.dp, vertical = 1.dp)) { Tx(z.label, 10.5, X, Color.White) } }
            if (p.fake) Box(Modifier.align(Alignment.BottomStart).padding(4.dp).clip(RoundedCornerShape(8.dp)).background(hex(0xfde68a)).padding(horizontal = 6.dp)) { Tx("⚠️ خصم مشكوك", 10.5, X, hex(0x7c2d12)) }
            DropdownMenu(menu, { menu = false }, containerColor = Color.White) {
                DropdownMenuItem({ Tx(if (on) "شيل من منتجاتي" else "ضيف لمنتجاتي") }, { menu = false; app.toggleFav(p) }); if (app.feature("list")) DropdownMenuItem({ Tx("ضيف لقايمة المشتريات") }, { menu = false; app.addToList(p) }); DropdownMenuItem({ Tx("مشاركة") }, { menu = false; share(p) }) }
        }
        Column(Modifier.padding(start = 10.dp, end = 10.dp, top = 6.dp), Arrangement.spacedBy(4.dp)) {
            StoreTag(p.store); Tx(p.title, 13.0, lines = 2, min = 2)
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) { Row(verticalAlignment = Alignment.Bottom) { Tx(fmt(p.price), 17.0, K, lines = 1); Tx(" ج.م", 11.0, c = Mute, lines = 1, m = Modifier.padding(bottom = 3.dp)) }; if (p.was > 0) Tx(fmt(p.was), 12.0, c = hex(0x8a93a3), strike = true, lines = 1, m = Modifier.padding(bottom = 2.dp)) }
            unit?.let { Tx(it, 12.0, c = Mute) }
            if (p.was - p.price >= 1 && !p.fake) Box(Modifier.clip(CircleShape).background(hex(0xffe066)).padding(horizontal = 9.dp, vertical = 1.dp)) { Tx("وفّر ${fmt(p.was - p.price)} جنيه", 11.5, X, hex(0x3d2f00)) }
            Compare(p); sure?.let { Tx("✓ السعر متأكد منه ${ago(it)}", 11.0, c = hex(0x15803d), lines = 1) }
        }
        if (fill) Spacer(Modifier.weight(1f))
        Row(Modifier.padding(start = 10.dp, end = 10.dp, top = 6.dp, bottom = 11.dp).fillMaxWidth().press(if (on) "شيل من منتجاتي" else "ضيف لمنتجاتي") { hap.performHapticFeedback(HapticFeedbackType.TextHandleMove); app.toggleFav(p) }.box(11, if (on) Mint else Peach, null).height(40.dp), Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Ic(if (on) Icons.Rounded.Check else Icons.Rounded.Add, 16, if (on) Green else Rust); Tx(if (on) "في منتجاتي" else "ضيف لمنتجاتي", 12.5, X, if (on) Green else Rust, lines = 1) }
    }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable fun Compare(p: Product) { val o by remember(p) { derivedStateOf { app.others(p) } }
    if (o.isNotEmpty()) { Box(Modifier.fillMaxWidth().padding(top = 3.dp).height(1.dp).drawBehind { drawLine(hex(0xe3e5ea), Offset.Zero, Offset(size.width, 0f), 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 8f))) })
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) { o.forEach { x -> val low = x.price < p.price - 0.009; Row(Modifier.semantics(true) { contentDescription = "${app.store(x.store).name} ${fmt(x.price)} جنيه" }, Arrangement.spacedBy(4.dp), Alignment.CenterVertically) { StoreLogo(app.store(x.store), 18); Tx("${fmt(x.price)} ج", 12.0, if (low) K else B, if (low) hex(0x0f7a3d) else hex(0x4b5563), lines = 1) } } } }
    else if (app.feature("compare")) app.cmp[p.id]?.let { c -> Tx(if (p.price <= c.second + 0.009 || c.third == p.store) "🏷️ أرخص سعر بين ${if (c.first == 2) "متجرين" else "${c.first} متاجر"}" else "💡 أرخص في ${app.store(c.third).name} بـ ${fmt(c.second)} ج", 12.0, c = hex(0x0f7a3d), lines = 2) }
}
/** كارتين في الصف على الموبايل، وأكتر على التابلت */
@Composable fun cols() = (LocalConfiguration.current.screenWidthDp / 200).coerceIn(2, 6)
fun LazyListScope.cards(rows: List<Product>, n: Int, last: () -> Unit = {}) { val g = rows.chunked(n); items(g.size, { g[it][0].id }) { i -> if (i >= g.size - 3) LaunchedEffect(g.size) { last() }; Row(Modifier.padding(horizontal = 16.dp, vertical = 5.dp), Arrangement.spacedBy(10.dp)) { g[i].forEach { Card(it, Modifier.weight(1f)) }; repeat(n - g[i].size) { Spacer(Modifier.weight(1f)) } } } }
fun LazyListScope.skeletons() = items(4) { Row(Modifier.padding(horizontal = 16.dp, vertical = 5.dp), Arrangement.spacedBy(10.dp)) { Skeleton(m = Modifier.weight(1f)); Skeleton(m = Modifier.weight(1f)) } }
/** ١٦ كارت في الصف: اللي باين الأول، والباقي كارتين كل لحظة، عشان الشاشة متهنجش على الموبايلات الضعيفة. h = ارتفاع الصف كامل، عشان مينطش لما نرجعله */
@Composable fun Rail(rows: List<Product>) { val st = rememberScrollState(); var n by remember { mutableIntStateOf(if (st.value > 0) 16 else 4) }; var h by rememberSaveable { mutableIntStateOf(0) }; val now = remember { intArrayOf(0) }; val was = remember { arrayOf(rows) }; val min = with(LocalDensity.current) { h.toDp() }
    LaunchedEffect(rows) { if (was[0] !== rows) { was[0] = rows; h = 0 }; if (rows.isEmpty()) return@LaunchedEffect; while (n < 16) { withFrameNanos {}; n += 2 }; repeat(2) { withFrameNanos {} }; h = now[0] }
    Row(Modifier.fillMaxWidth().horizontalScroll(st).padding(horizontal = 16.dp).heightIn(min).height(IntrinsicSize.Max).onSizeChanged { now[0] = it.height }, Arrangement.spacedBy(10.dp)) { if (rows.isEmpty()) repeat(4) { Skeleton(m = Modifier.width(166.dp)) }; rows.take(n).forEach { key(it.id) { Card(it, Modifier.width(166.dp), true) } } } }

@Composable fun TopBar(bottom: Int = 14) {
    var q by remember(app.filter.q) { mutableStateOf(app.filter.q) }; var now by remember { mutableLongStateOf(System.currentTimeMillis()) }; val lo = LocalLifecycleOwner.current; LaunchedEffect(lo) { lo.repeatOnLifecycle(Lifecycle.State.RESUMED) { while (true) { now = System.currentTimeMillis(); delay(1000) } } }
    val fm = LocalFocusManager.current; fun go() { val v = q.trim(); fm.clearFocus(); if (v.isNotEmpty()) app.openDeals { it.copy(q = v) } }
    Box { HeadBg(Modifier.matchParentSize())
        Column(Modifier.statusBarsPadding().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = bottom.dp), Arrangement.spacedBy(12.dp)) {
            app.announcement?.let { Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Brand).padding(vertical = 7.dp, horizontal = 8.dp), Alignment.Center) { Tx(it, 13.0, c = Color.White, center = true) } }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Res(R.drawable.logo, Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)))
                Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { Tx("عروض متتفوتش", 20.0, K); Row(Modifier.clip(CircleShape).background(Color.White.copy(alpha = .75f)).border(1.dp, hex(0xebe4da), CircleShape).padding(horizontal = 10.dp, vertical = 2.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Box(Modifier.size(8.dp).clip(CircleShape).background(hex(0x4ade80))); Tx("مباشر · ${clock(now)}", 13.0, X) } }
                Box(Modifier.press("حسابي") { app.go(Route.Me) }.size(44.dp).clip(CircleShape).background(Color.White.copy(alpha = .75f)).border(1.dp, hex(0xebe4da), CircleShape), Alignment.Center) { Ic(Icons.Outlined.AccountCircle, 26) }
            }
            SearchBox("ابحث عن أي منتج… في جميع المتاجر", q, { q = it }, 16.0, ::go) { q = ""; if (app.filter.q.isNotEmpty()) app.openDeals() }
        } }
}
@Composable fun SearchBox(hint: String, q: String, set: (String) -> Unit, size: Double = 15.0, go: () -> Unit = {}, clear: () -> Unit = { set("") }) = Row(Modifier.fillMaxWidth().box(14, line = hex(0xe6ddd1), w = 1.5).padding(start = 14.dp).height(48.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    Ic(Icons.Rounded.Search, 22, Brand); BasicTextField(q, set, Modifier.weight(1f).semantics { contentDescription = hint }, textStyle = ty(size), singleLine = true, cursorBrush = SolidColor(Deep), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { go() })) { f -> Box(contentAlignment = Alignment.CenterStart) { if (q.isEmpty()) Tx(hint, size, c = Mute, lines = 1); f() } }
    if (q.isNotEmpty()) Box(Modifier.press("امسح البحث", f = clear).size(44.dp), Alignment.Center) { Ic(Icons.Rounded.Cancel, 20, hex(0x9ca3af)) } }
private fun clock(t: Long): String { val c = Calendar.getInstance().apply { timeInMillis = t }; val h = c.get(Calendar.HOUR_OF_DAY); return String.format(java.util.Locale.ENGLISH, "%d:%02d:%02d", if (h % 12 == 0) 12 else h % 12, c.get(Calendar.MINUTE), c.get(Calendar.SECOND)) + if (h < 12) " ص" else " م" }
@Composable fun NavHead(t: String, end: @Composable RowScope.() -> Unit = {}) = Row(Modifier.fillMaxWidth().background(Bg).statusBarsPadding().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.press("رجوع") { app.back() }.size(44.dp).clip(CircleShape).background(Color.White).border(1.dp, Hair, CircleShape), Alignment.Center) { Ic(Icons.AutoMirrored.Outlined.KeyboardArrowRight, 24, m = Modifier.graphicsLayer(scaleX = -1f)) }; Tx(t, 17.0, K, m = Modifier.weight(1f), center = true, lines = 1); Row(Modifier.widthIn(min = 44.dp), Arrangement.End, content = end) }
