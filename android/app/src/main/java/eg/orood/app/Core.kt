package eg.orood.app

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.URLEncoder
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.TimeUnit

const val ANON = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVud3p2aGR3eG1sbWtudmd2cmhwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMjQ5MzUsImV4cCI6MjExMDYwMDkzNX0.g_500nSaAP5lF6N69ofsvozust1BpzbBU7kZXtooAyM"

// ───── JSON: السيرفر ساعات بيبعت الرقم كرقم وساعات كنص
fun JSONObject.str(k: String): String? = if (isNull(k)) null else optString(k)
fun JSONObject.num(k: String): Double? = if (isNull(k)) null else when (val v = opt(k)) { is Number -> v.toDouble(); is String -> v.toDoubleOrNull(); else -> null }
fun JSONObject.obj(k: String): JSONObject? = optJSONObject(k)
fun JSONArray?.objs(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }
fun JSONArray?.strs(): List<String> = if (this == null) emptyList() else (0 until length()).mapNotNull { if (isNull(it)) null else optString(it) }
fun J(vararg p: Pair<String, Any?>) = JSONObject().apply { p.forEach { (k, v) -> put(k, v ?: JSONObject.NULL) } }
fun arr(x: Collection<Any>) = JSONArray().apply { x.forEach { put(it) } }

data class Product(
    val id: String, val store: String, val title: String, val image: String? = null, val url: String? = null, val category: String? = null,
    val price: Double, val listPrice: Double? = null, val prevPrice: Double? = null, val lowPrice: Double? = null, val highPrice: Double? = null,
    val discountPct: Double? = null, val dropPct: Double? = null, val score: Double? = null, val fake: Boolean = false, val inStock: Boolean = true,
    val lastChange: String? = null, val firstSeen: String? = null, val lastSeen: String? = null, val best: List<Product> = emptyList(),
) {
    val was: Double get() { val l = listPrice; if (l != null && l > price) return l; val p = prevPrice; if ((dropPct ?: 0.0) > 0 && p != null && p > price) return p; return 0.0 }
    val pct: Int get() { val d = discountPct; if (d != null && d > 0) return Math.round(d).toInt(); return if (was > 0) Math.round((1 - price / was) * 100).toInt() else 0 }
    fun json(): JSONObject = J("id" to id, "store" to store, "title" to title, "price" to price, "image" to image, "url" to url, "category" to category, "list_price" to listPrice, "prev_price" to prevPrice, "low_price" to lowPrice, "high_price" to highPrice,
        "discount_pct" to discountPct, "drop_pct" to dropPct, "score" to score, "fake_discount" to fake, "in_stock" to inStock, "last_change" to lastChange, "first_seen" to firstSeen, "last_seen" to lastSeen)
    companion object {
        fun of(j: JSONObject?): Product? {
            val id = j?.str("id") ?: return null
            val b = when (val x = j.opt("best")) { is JSONObject -> listOfNotNull(of(x)); is JSONArray -> x.objs().mapNotNull { of(it) }; else -> emptyList() }
            return Product(id, j.str("store") ?: "", j.str("title") ?: "", j.str("image"), j.str("url"), j.str("category"), j.num("price") ?: 0.0, j.num("list_price"), j.num("prev_price"), j.num("low_price"), j.num("high_price"),
                j.num("discount_pct"), j.num("drop_pct"), j.num("score"), j.optBoolean("fake_discount", false), if (j.isNull("in_stock")) true else j.optBoolean("in_stock", true), j.str("last_change"), j.str("first_seen"), j.str("last_seen"), b)
        }
    }
}
fun JSONArray?.products() = objs().mapNotNull { Product.of(it) }
/** الشغل التقيل بعيد عن خيط الشاشة، عشان التقليب يفضل ناعم على الموبايلات الضعيفة */
suspend fun <T> bg(f: () -> T): T = withContext(Dispatchers.Default) { f() }
data class Store(val id: String, val name: String, val domain: String, val logo: String?, val on: Boolean)
data class Cat(val id: String, val icon: String, val name: String)

// ───── تواريخ وأرقام
private val EN = Locale.ENGLISH
fun parseDate(s: String?): Long? { if (s == null || s.length < 19) return null; return runCatching { SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", EN).apply { timeZone = TimeZone.getTimeZone("UTC") }.parse(s.substring(0, 19).replace(' ', 'T'))?.time }.getOrNull() }
fun iso(t: Long): String = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", EN).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(t))
fun fmt(n: Double?): String = if (n == null) "" else DecimalFormat("#,##0", DecimalFormatSymbols(EN)).apply { roundingMode = java.math.RoundingMode.HALF_UP }.format(n)
/** زي fmt بس بيبين القروش لو موجودة */
fun money(n: Double): String = if (Math.abs(n - Math.round(n)) < 0.005) fmt(n) else String.format(EN, "%.2f", n)
fun ago(t: Long?): String {
    if (t == null) return ""
    val s = (System.currentTimeMillis() - t) / 1000
    return when { s < 60 -> "دلوقتي"; s < 3600 -> "من ${s / 60} د"; s < 86400 -> "من ${s / 3600} س"; else -> "من ${s / 86400} يوم" }
}
/** متوفر فعلاً: المتجر قايل موجود، وشفناه من أقل من ٦ أيام */
fun stocked(p: Product): Boolean = p.inStock && p.price >= 1 && (parseDate(p.lastSeen)?.let { System.currentTimeMillis() - it < 6 * 86400_000L } ?: true)
fun newer(a: String, b: String): Boolean { val x = a.split('.').map { it.toIntOrNull() ?: 0 }; val y = b.split('.').map { it.toIntOrNull() ?: 0 }; for (i in 0 until maxOf(x.size, y.size)) { val d = x.getOrElse(i) { 0 } - y.getOrElse(i) { 0 }; if (d != 0) return d > 0 }; return false }

/** اللي المدير خفاه من لوحة التطبيق */
object Hide { @Volatile var ids = setOf<String>(); @Volatile var stores = setOf<String>(); fun ok(p: Product) = p.id !in ids && p.store !in stores }

fun cheapTop(rows: List<Product>, shown: MutableSet<String> = HashSet(), ok: ((Product) -> Boolean)? = null): List<Product> {
    val out = ArrayList<Product>()
    for (p in rows) { val b = p.best.firstOrNull() ?: p; if (b.price < 1 || !Hide.ok(b)) continue; if (p.best.isNotEmpty() && ok != null && !ok(b)) continue; if (shown.add(b.id)) out.add(b) }
    return out
}
val okDisc: (Product) -> Boolean = { (it.discountPct ?: 0.0) > 0 }
val okDrop: (Product) -> Boolean = { (it.dropPct ?: 0.0) > 0 }
val okLow: (Product) -> Boolean = { p -> p.lowPrice != null && p.highPrice != null && p.price <= p.lowPrice && p.highPrice > p.price }
fun marketSort(r0: List<Product>, sort: String, store: String = ""): List<Product> {
    val r = if (store.isEmpty()) cheapTop(r0) else r0.filter { it.store == store }.distinctBy { it.id }
    fun low(x: Product) = if (x.lowPrice != null && x.price <= x.lowPrice) 1 else 0
    return when (sort) {
        "new" -> r.sortedByDescending { it.lastChange ?: "" }; "score" -> r.sortedByDescending { it.score ?: 0.0 }; "drop" -> r.sortedByDescending { it.dropPct ?: 0.0 }
        "low" -> r.sortedWith(compareByDescending<Product> { low(it) }.thenByDescending { it.discountPct ?: 0.0 }); "cheap" -> r.sortedBy { it.price }; "exp" -> r.sortedByDescending { it.price }
        else -> r.sortedByDescending { it.discountPct ?: 0.0 }
    }
}
val allCats = listOf("" to "🛍️" to "الكل", "dairy" to "🥛" to "ألبان وبيض وجبن", "meat" to "🍗" to "لحوم وفراخ وسمك", "fresh" to "🥬" to "خضار وفاكهة", "pantry" to "🍚" to "بقالة وزيوت ورز", "bakery" to "🍞" to "مخبوزات وفطار", "drinks" to "🥤" to "مشروبات وقهوة وشاي", "snacks" to "🍫" to "سناكس وحلويات", "frozen" to "🧊" to "مجمدات وآيس كريم",
    "cleaning" to "🧽" to "منظفات ومستلزمات البيت", "personal" to "🧴" to "عناية شخصية وتجميل", "baby" to "🍼" to "أطفال", "pets" to "🐾" to "حيوانات أليفة", "other" to "📦" to "أخرى").map { Cat(it.first.first, it.first.second, it.second) }
val allSorts = listOf("new" to "الأحدث", "score" to "الأكثر تميزاً", "pct" to "الأعلى خصماً", "drop" to "الأكبر انخفاضاً في السعر", "low" to "أقل سعر مسجّل", "cheap" to "السعر: من الأقل للأعلى", "exp" to "السعر: من الأعلى للأقل")
val allPcts = listOf(0 to "أي خصم", 20 to "+20%", 40 to "+40%", 60 to "+60%", 80 to "+80%")
val allSince = listOf(0 to "أي وقت", 1 to "آخر ساعة", 24 to "آخر 24 ساعة", 168 to "آخر أسبوع")

data class Filter(val type: String = "", val store: String = "", val cat: String = "", val sort: String = "new", val q: String = "", val stores: List<String> = emptyList(), val pct: Int = 0, val since: Int = 0, val all: Boolean = false) {
    val active get() = (if (cat.isEmpty()) 0 else 1) + (if (pct > 0) 1 else 0) + (if (since > 0) 1 else 0) + (if (stores.isEmpty()) 0 else 1)
    fun path(offset: Int, minDiscount: Int, live: List<String>, limit: Int = PAGE): String {
        if (q.isNotEmpty()) {
            var p = "search?q=${API.enc(q)}&sort=$sort&limit=$limit&offset=$offset"
            val ss = if (store.isEmpty()) stores else listOf(store)
            if (ss.isNotEmpty()) p += "&stores=" + API.enc(ss.joinToString(",")); if (cat.isNotEmpty()) p += "&cat=$cat"; if (type.isNotEmpty()) p += "&type=$type"; if (pct > 0) p += "&pct=$pct"; if (since > 0) p += "&since=$since"
            return p
        }
        if (all && store.isNotEmpty()) {
            var p = "products?select=${API.COLS}&store=eq.$store&hidden=is.false&in_stock=is.true"; if (cat.isNotEmpty()) p += "&category=eq.$cat"
            val o = mapOf("cheap" to "price.asc", "exp" to "price.desc", "pct" to "discount_pct.desc.nullslast,last_change.desc")[sort] ?: "last_change.desc"
            return "$p&order=$o&limit=$limit&offset=$offset"
        }
        var p = "deals_feed?select=" + API.COLS
        if (store.isNotEmpty()) p += "&store=eq.$store" else if (stores.isNotEmpty()) p += "&store=in.(${stores.joinToString(",")})"
        when (type) { "drop" -> p += "&drop_pct=gt.0"; "disc" -> p += "&discount_pct=gt.0"; "lowest" -> p += "&drop_pct=gt.0&low_at=not.is.null"; else -> if (minDiscount > 0 && pct == 0) p += "&or=(discount_pct.gte.$minDiscount,drop_pct.gt.0)" }
        if (since > 0) p += "&last_change=gte." + iso((System.currentTimeMillis() - since * 3600_000L) / 600_000 * 600_000)
        if (cat.isNotEmpty()) p += "&category=eq.$cat"; if (pct > 0) p += "&discount_pct=gte.$pct"
        val o = mapOf("new" to "last_change.desc", "score" to "score.desc.nullslast,last_change.desc", "pct" to "discount_pct.desc.nullslast", "low" to "low_at.desc.nullslast", "cheap" to "price.asc", "exp" to "price.desc", "drop" to "drop_pct.desc.nullslast,last_change.desc")[sort] ?: "last_change.desc"
        if ((sort == "drop" || sort == "low") && type.isEmpty()) p += "&drop_pct=gt.0"
        p += "&order=$o&limit=$limit&offset=$offset"
        if (store.isEmpty() && stores.isEmpty()) p += if (live.isEmpty()) "&store=not.in.(amazon,amazon_resale,amazon_now)" else "&store=in.(${live.joinToString(",")})"
        return p
    }
    fun ok(b: Product) = (type != "drop" || okDrop(b)) && (type != "lowest" || (okDrop(b) && b.price <= (b.lowPrice ?: 0.0))) && (type != "disc" || okDisc(b)) && (pct == 0 || (b.discountPct ?: 0.0) >= pct)
    companion object { const val PAGE = 30 }
}

/** نفس سيرفر الموقع ونفس الطلبات بتاعة نسخة الآيفون */
object API {
    const val SITE = "https://orood-eg.vercel.app"
    var proxy: String? = null      // نسخة الاختبار بس
    val BASE get() = proxy?.let { "$it/site" } ?: SITE
    val SB get() = (proxy?.let { "$it/sb" } ?: "https://unwzvhdwxmlmknvgvrhp.supabase.co") + "/rest/v1/"
    const val COLS = "id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change"
    val http: OkHttpClient by lazy { OkHttpClient.Builder().connectTimeout(15, TimeUnit.SECONDS).readTimeout(20, TimeUnit.SECONDS).build() }
    fun enc(s: String): String = URLEncoder.encode(s, "UTF-8").replace("+", "%20")
    suspend fun get(u: String, auth: Boolean = false, post: String? = null): String = withContext(Dispatchers.IO) {
        val r = Request.Builder().url(u); if (auth) r.header("apikey", ANON).header("Authorization", "Bearer $ANON"); if (post != null) r.post(post.toRequestBody("application/json".toMediaType()))
        http.newCall(r.build()).execute().use { if (auth) it.headers.getDate("Date")?.let { d -> skew = d.time - System.currentTimeMillis() }; if (!it.isSuccessful) throw IOException("HTTP ${it.code}"); it.body!!.string() }
    }
    @Volatile var skew = 0L      // فرق ساعة السيرفر عن ساعة الموبايل
    suspend fun site(p: String) = get(BASE + p)
    suspend fun direct(p: String) = get(SB + p, true)
    fun rows(s: String) = JSONArray(s).products().filter(Hide::ok).distinctBy { it.id }
    suspend fun feed(p: String): List<Product> = page(p).first
    /** الرقم = عدد اللي السيرفر بعته قبل ما نشيل المنتجات المخفية، عشان القايمة متقفش بدري لو المدير خفى حاجة */
    suspend fun page(p: String): Pair<List<Product>, Int> { val t = site(if (p.startsWith("search?")) "/api/$p" else "/api/feed?p=" + enc(p)); return bg { rows(t) to JSONArray(t).length() } }
    suspend fun product(id: String) = rows(direct("products?id=eq.${enc(id)}&select=*")).firstOrNull()
    suspend fun products(ids: List<String>): List<Product> = if (ids.isEmpty()) emptyList() else direct("products?id=in.(${ids.joinToString(",") { "%22" + enc(it) + "%22" }})&select=*").let { t -> bg { rows(t) } }
    suspend fun history(id: String): List<Pair<Long, Double>> = JSONArray(direct("price_history?product_id=eq.${enc(id)}&select=price,at&order=at.asc&limit=500")).objs().mapNotNull { j -> val p = j.num("price"); val t = parseDate(j.str("at")); if (p != null && t != null) t to p else null }
    suspend fun compare(id: String) = rows(site("/api/cmp?id=" + enc(id)))
    suspend fun live(id: String): JSONObject? = runCatching { JSONObject(site("/api/live?id=" + enc(id))) }.getOrNull()
}

/** ملفات محفوظة على الموبايل */
object Disk {
    lateinit var dir: File
    private fun f(k: String) = File(dir, "$k.json")
    @Synchronized fun raw(k: String): String? = runCatching { f(k).takeIf { it.exists() }?.readText() }.getOrNull()
    @Synchronized fun put(k: String, s: String?) { runCatching { if (s == null) f(k).delete() else { val t = File(dir, "$k.tmp"); t.writeText(s); t.renameTo(f(k)) } } }
    fun obj(k: String) = raw(k)?.let { runCatching { JSONObject(it) }.getOrNull() }
    fun arr(k: String) = raw(k)?.let { runCatching { JSONArray(it) }.getOrNull() }
}
fun List<Product>.json() = arr(map { it.json() })
fun famOf(j: JSONObject?): Map<String, List<Product>> = j?.keys()?.asSequence()?.associateWith { j.optJSONArray(it).products() } ?: emptyMap()
fun famJson(m: Map<String, List<Product>>) = JSONObject().apply { m.forEach { (k, v) -> put(k, v.json()) } }

// ───── الحجم وسعر الكيلو من اسم المنتج — نفس قواعد الموقع
data class PackSize(val q: Double, val u: String, val n: Double, val label: String)
private val units = mapOf("كجم" to "كجم", "كيلوجرام" to "كجم", "كيلو جرام" to "كجم", "كيلو" to "كجم", "ك" to "كجم", "kilo" to "كجم", "kg" to "كجم", "kgs" to "كجم", "k" to "كجم", "جم" to "جم", "جرام" to "جم", "جرامات" to "جم", "غرام" to "جم", "غ" to "جم", "ج" to "جم", "g" to "جم", "gm" to "جم", "gms" to "جم", "gr" to "جم", "gram" to "جم", "grams" to "جم", "مل" to "مل", "ملي" to "مل", "مللي" to "مل", "ملل" to "مل", "ml" to "مل", "لتر" to "لتر", "ل" to "لتر", "l" to "لتر", "lt" to "لتر", "ltr" to "لتر", "liter" to "لتر", "litre" to "لتر", "liters" to "لتر")
private const val ONE = "(?:جم|جرام|مللي|ملي|مل|لتر|كجم|كيلو|gm|g|ml|l|kg)"
private val sizeRe = Regex("(^|[^0-9.,/\\\\+a-z\\u0621-\\u064a])([0-9]+(?:[.,][0-9]+)?)\\s*-?\\s*(" + units.keys.sortedWith(compareByDescending<String> { it.length }.thenBy { it }).joinToString("|") + ")(?![0-9a-z\\u0621-\\u064a])")
private val plusRe = Regex("[0-9]\\s*\\+\\s*[0-9]"); private val res48 = Regex("(?<![a-z0-9_])[48]k(?![a-z0-9_]).*|(?<![a-z0-9_])tv(?![a-z0-9_])|uhd|شاشة"); private val digK = Regex("[0-9]\\s*k(?![a-z0-9_])")
private val cmRe = Regex("سم|cm|inch|بوصة|مخدة|فوطة|فوطه|منشفة|كيس|اكياس|أكياس"); private val x1 = Regex("[0-9]\\s*[x×*]\\s*1(?![0-9])")
private val packA = Regex("(?:^|[^0-9.])([0-9]{1,2})\\s*[x×*]\\s*[0-9]+(?:[.,][0-9]+)?\\s*$ONE"); private val packB = Regex("[0-9]\\s*$ONE\\s*[x×*]\\s*([0-9]{1,2})(?![0-9.])")
private fun trim0(d: Double, p: Int): String { var s = String.format(EN, "%.${p}f", d); if (s.contains('.')) s = s.trimEnd('0').trimEnd('.'); return s }
fun sizeOf(title: String): PackSize? {
    var t = title.lowercase(Locale.ROOT); "٠١٢٣٤٥٦٧٨٩".forEachIndexed { i, c -> t = t.replace(c, '0' + i) }
    t = t.replace('٫', '.').replace("\u200e", "").replace("\u200f", "").replace("\u0640", "")
    fun base(q: Double, u: String) = if (u == "كجم") q * 1000 to "جم" else if (u == "لتر") q * 1000 to "مل" else q to u
    val all = sizeRe.findAll(t).mapNotNull { m -> val q = m.groupValues[2].replace(',', '.').toDoubleOrNull(); val u = units[m.groupValues[3]]; if (q != null && u != null && q > 0 && q < 10000) q to u else null }.toList()
    val f = all.firstOrNull() ?: return null
    if (all.map { base(it.first, it.second) }.toSet().size > 1 || plusRe.containsMatchIn(t)) return null
    val (q, u) = base(f.first, f.second)
    if (q < 1 || q > 30000 || (res48.containsMatchIn(t) && digK.containsMatchIn(t))) return null
    val cm = cmRe.containsMatchIn(t); if (!cm && x1.containsMatchIn(t)) return null
    val n = (if (cm) null else packA.find(t)?.groupValues?.get(1) ?: packB.find(t)?.groupValues?.get(1))?.toDoubleOrNull()?.takeIf { it > 1 } ?: 1.0
    val lb = if (q >= 1000) trim0(q / 1000, 2) + " " + (if (u == "جم") "كجم" else "لتر") else trim0(q, 1) + " " + u
    return PackSize(q, u, n, if (n > 1) "${n.toInt()} × $lb" else lb)
}
private val upNo = Regex("[0-9]\\s*(?:w|watt|وات|v|فولت)(?![a-z\\u0621-\\u064a])|washing machine|washer|dryer|inverter|chopper|كبة|مكواة|iron(?![a-z0-9_])|ميكروويف|سخان|غلاي|خلاط|عجان|قلاي|شنط|حقيب|سلة|باسكت|ترمس|تيرمس|مج |كوب|علبة ثلاجة|علبه ثلاجه|طقم|حل[ةه] |طنجر|فرن|ثلاج|غسال|مكنس|كيس|أكياس|اكياس|مخد|فوط|منشف|لحاف|بطاني|سجاد|برفان|بارفان|عطر|سيروم|مكياج|روج|كونسيلر|ماسكارا|microwave|heater|kettle|blender|mixer|kitchen machine|fryer|oven|fridge|refrigerator|freezer|mini bar|minibar|backpack|(?<![a-z0-9_])bags?(?![a-z0-9_])|(?<![a-z0-9_])bin(?![a-z0-9_])|basket|container|thermos|flask|(?<![a-z0-9_])(?:mug|cup|jug|pot|edp|edt)(?![a-z0-9_])|cooker|vacuum|pillow|towel|duvet|perfume|parfum|serum|mascara|concealer|lipstick", RegexOption.IGNORE_CASE)
fun unitPrice(title: String, price: Double): String? {
    if (price <= 0) return null; val z = sizeOf(title) ?: return null; if (upNo.containsMatchIn(title)) return null
    val q = z.q * z.n; val u = price / q * 1000
    if (q < 50 || z.q >= 20000 || u > 3000 || price > 2500) return null
    return "${if (z.u == "جم") "الكيلو" else "اللتر"} بـ ${if (u >= 20) fmt(u) else trim0(u, 1)} ج"
}
