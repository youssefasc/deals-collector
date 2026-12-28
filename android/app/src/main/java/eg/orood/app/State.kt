package eg.orood.app

import android.app.Application
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateList
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

lateinit var ctx: Context
val main = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
val app by lazy { AppState() }
val acc by lazy { Account() }

class App : Application() { override fun onCreate() { super.onCreate(); ctx = this; Disk.dir = filesDir; Notifier.channels(); Watcher.schedule(); Thread { ImageStore.tidy() }.start()
    getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() { override fun onAvailable(n: Network) { main.launch { app.tick++; if (app.failed) app.refresh() } } }) } }

enum class Tab { HOME, DEALS, CATS, STORES, MINE }
sealed interface Route { data object Market : Route; data class Item(val id: String, val p: Product?) : Route; data object Me : Route; data object Admin : Route; data class Page(val p: String) : Route; data class User(val id: Int) : Route; data class Send(val id: Int, val name: String) : Route; data object Sub : Route }

data class ListItem(val p: Product, val qty: Int = 1, val done: Boolean = false) { val id get() = p.id; fun json() = J("p" to p.json(), "qty" to qty, "done" to done)
    companion object { fun of(j: JSONObject) = Product.of(j.obj("p"))?.let { ListItem(it, j.optInt("qty", 1), j.optBoolean("done")) } } }

/** اللي بيتحفظ على الحساب — نفس شكل نسخة الآيفون، عشان الحساب يشتغل على الاتنين */
data class Saved(val favs: List<Product> = emptyList(), val muted: Set<String> = emptySet(), val bases: Map<String, Double> = emptyMap(), val list: List<ListItem> = emptyList()) {
    fun json() = J("favs" to favs.json(), "muted" to arr(muted), "bases" to JSONObject(bases as Map<*, *>), "list" to arr(list.map { it.json() }))
    companion object {
        fun of(j: JSONObject?): Saved { if (j == null) return Saved(); val b = j.obj("bases"); return Saved(j.optJSONArray("favs").products().distinctBy { it.id }, j.optJSONArray("muted").strs().toSet(), b?.keys()?.asSequence()?.mapNotNull { k -> b.num(k)?.let { k to it } }?.toMap() ?: emptyMap(), j.optJSONArray("list").objs().mapNotNull { ListItem.of(it) }.distinctBy { it.id }) }
        fun join(a: Saved, b: Saved): Saved {
            val have = a.favs.map { it.id }.toSet(); val items = a.list.map { it.id }.toSet(); val add = b.favs.filter { it.id !in have }; val ids = add.map { it.id }.toSet()
            return Saved(a.favs + add, a.muted + b.muted.filter { it in ids }, a.bases + b.bases.filterKeys { it in ids }, a.list + b.list.filter { it.id !in items })
        }
    }
}

class AppState {
    var tab by mutableStateOf(Tab.HOME)
    val stacks: Map<Tab, SnapshotStateList<Route>> = Tab.entries.associateWith { mutableStateListOf() }
    var filter by mutableStateOf(Filter())
    var home by mutableStateOf<JSONObject?>(null); var best by mutableStateOf(listOf<Product>()); var lowest by mutableStateOf(listOf<Product>()); var disc by mutableStateOf(listOf<Product>()); var market by mutableStateOf(listOf<Product>()); var pinned by mutableStateOf(listOf<Product>())
    var checked by mutableStateOf(mapOf<String, Long>())
    /** آخر مرة اتأكدنا من سعر المنتج ده هو: الأحدث من لفة المتجر الكاملة، ومراجعة المنتج نفسه، وآخر تغيير */
    fun sure(p: Product): Long? = checked[p.store]?.let { maxOf(it, parseDate(p.lastSeen) ?: 0L, parseDate(p.lastChange) ?: 0L) }
    var config by mutableStateOf(JSONObject())
    var over by mutableStateOf(JSONObject())      // إعدادات لوحة تحكم التطبيق، وليها الأولوية
    var cmp by mutableStateOf(mapOf<String, Triple<Int, Double, String>>())
    val groups = mutableStateMapOf<String, List<Product>>()
    private val asked = HashSet<String>()
    var favs by mutableStateOf(listOf<Product>()); var muted by mutableStateOf(setOf<String>()); var fam by mutableStateOf(mapOf<String, List<Product>>()); var bases by mutableStateOf(mapOf<String, Double>())
    var notes by mutableStateOf(listOf<Note>()); var list by mutableStateOf(listOf<ListItem>()); var offers by mutableStateOf(mapOf<String, List<Product>>())
    var mine by mutableStateOf("items"); var showList by mutableStateOf(false)
    var tick by mutableStateOf(0)      // بيزيد لما النت يرجع أو التطبيق يتفتح، فالصور اللي فشلت بتتجرب تاني
    var failed by mutableStateOf(false); var toast by mutableStateOf<String?>(null)

    companion object {
        val base = listOf(Triple("carrefour", "كارفور", "carrefouregypt.com"), Triple("talabat", "طلبات مارت", "talabat.com"), Triple("noon_minutes", "نون مينتس", "noon.com"), Triple("spinneys", "سبينيس", "spinneys-egypt.com"), Triple("hyperone", "هايبر وان", "hyperone.com.eg"), Triple("breadfast", "بريد فاست", "breadfast.com"))
        val hidden = setOf("amazon", "amazon_resale", "amazon_now")
        /** ملف «موجود في كام متجر»: ٧٠٠ كيلو، فبيتقري بعيد عن خيط الشاشة */
        fun cmpOf(s: String): Map<String, Triple<Int, Double, String>>? = runCatching { JSONArray(s).optJSONObject(0)?.obj("v")?.let { v -> v.keys().asSequence().mapNotNull { k -> v.optJSONArray(k)?.takeIf { it.length() >= 3 }?.let { k to Triple(it.optInt(0), it.optDouble(1), it.optString(2)) } }.toMap() } }.getOrNull()
        val colors = mapOf("breadfast" to (0xf6ecf6 to 0x7a1f7a), "talabat" to (0xfff0e8 to 0xc8460a), "carrefour" to (0xebf1fb to 0x1f4fa8), "hyperone" to (0xeef1fb to 0x0d3aa9), "spinneys" to (0xecf6ef to 0x2e7d4f), "noon_minutes" to (0xfffbe0 to 0x8a7300))
    }
    // ── المتاجر والإعدادات
    private fun shop(j: JSONObject?, k: String) = j?.obj("stores")?.obj(k)
    // بيتحسبوا مرة واحدة، ومن جديد بس لما الإعدادات تتغير: كل كارت بيسأل عنهم كذا مرة
    val siteStores: List<Store> by derivedStateOf {
        val o = config.obj("stores"); val extra = o?.keys()?.asSequence()?.filter { k -> base.none { it.first == k } }?.sorted()?.map { Triple(it, o.obj(it)?.str("name") ?: it, o.obj(it)?.str("domain") ?: "") }?.toList() ?: emptyList()
        val all = (base + extra).mapNotNull { (k, n, d) -> val c = o?.obj(k); if (k in hidden || c?.optBoolean("hidden") == true) null else Store(k, c?.str("name") ?: n, d, c?.str("logo"), if (c != null && !c.isNull("on")) c.optBoolean("on") else base.any { it.first == k }) }
        all.withIndex().sortedBy { (i, s) -> shop(over, s.id)?.num("order")?.toInt() ?: (100 + i) }.map { it.value }
    }
    val stores by derivedStateOf { siteStores.filter { shop(over, it.id)?.optBoolean("hidden") != true } }
    val liveStores by derivedStateOf { stores.filter { it.on } }
    fun store(k: String) = siteStores.firstOrNull { it.id == k } ?: Store(k, "المتجر", "", null, true)
    val minDiscount get() = (over.num("min_discount") ?: config.num("min_discount") ?: 10.0).toInt()
    val defaultSort get() = over.str("default_sort") ?: config.str("default_sort") ?: "new"
    val channel get() = config.str("channel_url")?.takeIf { it.startsWith("http") } ?: "https://t.me/offer_egypt"
    val announcement: String? get() = listOf(over, config).firstNotNullOfOrNull { it.obj("announcement")?.takeIf { a -> a.optBoolean("on") }?.str("text")?.takeIf { t -> t.isNotBlank() } }
    val maintenance: String? get() = listOf(over, config).firstNotNullOfOrNull { it.obj("maintenance")?.takeIf { m -> m.optBoolean("on") }?.let { m -> m.str("text")?.takeIf { t -> t.isNotBlank() } ?: "التطبيق تحت الصيانة حالياً، وسيعود قريباً." } }
    fun feature(k: String) = over.obj("features")?.let { if (it.isNull(k)) true else it.optBoolean(k, true) } ?: true
    val mustUpdate get() = over.str("min_version")?.let { newer(it, BuildConfig.VERSION_NAME) } ?: false
    val siteCats: List<Cat> by derivedStateOf { val h = config.optJSONArray("hidden_cats").strs(); val o = over.obj("cats")?.optJSONArray("order").strs(); allCats.filter { it.id !in h }.withIndex().sortedBy { (i, c) -> if (c.id.isEmpty()) -1 else o.indexOf(c.id).takeIf { it >= 0 } ?: (100 + i) }.map { it.value } }
    val cats by derivedStateOf { over.obj("cats")?.optJSONArray("hidden").strs().let { h -> siteCats.filter { it.id !in h } } }
    fun overlay(c: JSONObject) {
        val old = liveStores.map { it.id }.toSet(); over = c; Disk.put("appcfg", c.toString()); hide(); Disk.put("alerts_on", feature("alerts").toString()); if (!feature("list")) showList = false
        val now = liveStores.map { it.id }; if (old != now.toSet()) { Disk.put("live", arr(now).toString()); if (filter.store.isNotEmpty() && filter.store !in now) filter = Filter(sort = defaultSort); best = cheapTop(best); lowest = cheapTop(lowest); disc = cheapTop(disc); market = market.filter(Hide::ok); main.launch { refresh() } }
    }
    private fun hide() { Hide.ids = over.obj("products")?.optJSONArray("hidden").objs().mapNotNull { it.str("id") }.toSet(); val s = over.obj("stores"); Hide.stores = s?.keys()?.asSequence()?.filter { s.obj(it)?.optBoolean("hidden") == true }?.toSet() ?: emptySet() }

    // لازم يبقى بعد تعريف المتاجر والأقسام
    init {
        Disk.obj("appcfg")?.let { over = it; hide() }
        val s = Saved.of(J("favs" to Disk.arr("favs"), "muted" to Disk.arr("muted"), "bases" to Disk.obj("bases"), "list" to Disk.arr("list")))
        favs = s.favs; muted = s.muted; bases = s.bases; list = s.list; fam = famOf(Disk.obj("fam")); offers = famOf(Disk.obj("offers")); loadNotes()
        Disk.raw("home")?.let { runCatching { readHome(it) } }; Disk.raw("sections")?.let { runCatching { sections(it) } }
        main.launch { val m = bg { Disk.raw("cmp")?.let { cmpOf(it) } }; if (m != null && cmp.isEmpty()) cmp = m }
    }

    // ── التحميل
    private fun readHome(s: String) { val h = JSONObject(s); home = h; h.obj("config")?.let { merge(it) } }
    private fun merge(j: JSONObject) { val n = JSONObject(config.toString()); j.keys().forEach { n.put(it, j.get(it)) }; config = n }
    private fun sections(s: String) {
        val v = JSONArray(s).optJSONObject(0)?.obj("v") ?: return
        fun fix(k: String, ok: (Product) -> Boolean) = cheapTop(v.optJSONArray(k).products(), ok = ok).map { if (it.listPrice == null) it.copy(listPrice = it.highPrice) else it }
        fix("best", okDisc).let { if (it.isNotEmpty()) best = it }; fix("lowest", okLow).let { if (it.isNotEmpty()) lowest = it }
    }
    private var cmpAt = 0L
    private var freshAt = 0L
    /** force = المستخدم سحب للتحديث. غير كده مبنطلبش تاني قبل ٣ دقايق */
    suspend fun refresh(force: Boolean = true) = coroutineScope {
        if (!force && home != null && !failed && System.currentTimeMillis() - freshAt in 0..180_000L) return@coroutineScope
        val h = async { runCatching { API.site("/api/home") } }; val s = async { runCatching { API.site("/api/sections") } }
        launch { loadMarket() }; launch { loadChecked() }; launch { loadPinned() }; launch { loadCmp() }
        h.await().onSuccess { t -> runCatching { readHome(t); Disk.put("home", t) }; failed = false; freshAt = System.currentTimeMillis() }.onFailure { if (home == null) failed = true }
        s.await().onSuccess { t -> runCatching { sections(t); Disk.put("sections", t) } }
        runCatching { API.feed("deals_feed?select=${API.COLS}&image=not.is.null&fake_discount=is.false&discount_pct=gte.10&order=discount_pct.desc&limit=20&store=in.(${liveStores.joinToString(",") { it.id }})") }.onSuccess { r -> if (r.isNotEmpty()) disc = cheapTop(r, ok = okDisc).sortedByDescending { it.discountPct ?: 0.0 } }
        Unit
    }
    private suspend fun loadCmp() { if (cmp.isNotEmpty() && System.currentTimeMillis() - cmpAt in 0..600_000L) return; runCatching { val t = API.site("/api/cmp"); bg { cmpOf(t).also { if (it != null) Disk.put("cmp", t) } }?.let { cmp = it; cmpAt = System.currentTimeMillis() } } }
    suspend fun loadMarket() { runCatching { val t = API.site("/api/super"); market = bg { JSONArray(t).optJSONObject(0)?.optJSONArray("v").products().filter(Hide::ok).distinctBy { it.id } } } }
    suspend fun loadChecked() { runCatching { checked = JSONArray(API.site("/api/live?checked=1")).objs().mapNotNull { j -> val s = j.str("store"); val t = parseDate(j.str("at")); if (s != null && t != null) s to t else null }.toMap() } }
    suspend fun loadPinned() { val ids = over.obj("products")?.optJSONArray("pinned").objs().mapNotNull { it.str("id") }; if (ids.isEmpty()) { pinned = emptyList(); return }; runCatching { val r = API.products(ids); pinned = ids.mapNotNull { i -> r.firstOrNull { it.id == i } }.filter(::stocked) } }

    // ── المقارنة
    fun available(x: Product) = x.inStock && x.price > 0 && System.currentTimeMillis() - (parseDate(x.lastSeen) ?: 0L) < 6 * 86400_000L
    /** أول فتح بعد التسطيب: ملف «موجود في كام متجر» بيوصل بعد كام ثانية، فبنستناه بدل ما الكارت يفضل من غير أسعار باقي المتاجر */
    suspend fun cmpReady(ms: Long = 20_000) { val end = System.currentTimeMillis() + ms; while (cmp.isEmpty() && System.currentTimeMillis() < end) delay(400) }
    suspend fun loadGroup(id: String) { cmpReady(); if (id !in cmp || id in groups || !asked.add(id)) return; runCatching { API.compare(id) }.onSuccess { groups[id] = it }.onFailure { asked.remove(id) } }
    fun others(p: Product): List<Product> { if (!feature("compare")) return emptyList(); val live = liveStores.map { it.id }.toSet(); return (groups[p.id] ?: emptyList()).filter { it.store != p.store && it.store in live && available(it) }.sortedBy { it.price } }

    // ── منتجاتي: المنتج الواحد سطر واحد بكل متاجره
    fun fav(id: String) = favs.firstOrNull { it.id == id } ?: favs.firstOrNull { f -> fam[f.id]?.any { it.id == id } == true }
    fun isFav(id: String) = fav(id) != null
    fun toggleFav(p: Product) {
        val f = fav(p.id)
        if (f != null) { favs = favs.filter { it.id != f.id }; muted = muted - f.id; fam = fam - f.id; bases = bases - f.id; saveFavs(); say("اتشال من منتجاتي") }
        else { favs = listOf(p.copy(best = emptyList())) + favs; groups[p.id]?.takeIf { it.isNotEmpty() }?.let { fam = fam + (p.id to it) }; saveFavs(); say("اتضاف لمنتجاتي ✓ هنبلغك لو سعره نزل"); main.launch { loadFam(listOf(p.id)) } }
    }
    private fun writeFavs() { Disk.put("favs", favs.json().toString()); Disk.put("muted", arr(muted).toString()); Disk.put("fam", famJson(fam).toString()); Disk.put("bases", JSONObject(bases as Map<*, *>).toString()) }
    fun saveFavs() { writeFavs(); acc.changed() }
    suspend fun loadFam(only: List<String>? = null, full: Boolean = false) {
        val ids = only ?: favs.map { it.id }; if (ids.isEmpty()) return; val new = (if (only != null) Watcher.families(ids, fam) else Watcher.current(ids, "fam", full)) ?: return
        fam = fam + new.filterKeys { k -> favs.any { it.id == k } }; val had = favs.size; val (f, m) = Watcher.merge(favs, fam, muted); favs = f; muted = m
        val keep = favs.map { it.id }.toSet(); fam = fam.filterKeys { it in keep }; bases = bases.filterKeys { it in keep } + favs.filter { it.id !in bases }.mapNotNull { x -> fam[x.id]?.let { x.id to Watcher.base(x, it) } }
        if (favs.size != had) { saveFavs(); if (only != null) say("المنتج ده موجود في منتجاتي بكل متاجره ✓") } else writeFavs()
    }
    fun best(f: Product) = (fam[f.id] ?: emptyList()).filter(::stocked).minWithOrNull(compareBy({ it.price }, { it.store }))
    fun toggleAlert(id: String) { val on = id in muted; muted = if (on) muted - id else muted + id; Disk.put("muted", arr(muted).toString()); acc.changed(); say(if (!on) "🔕 مش هيوصلك إشعار للمنتج ده" else if (Notifier.allowed()) "🔔 هيوصلك إشعار لو سعره نزل" else "افتح إشعارات التطبيق من الإعدادات الأول") }
    /** صور بريدفاست الأصلية تقيلة جداً: لو نفس المنتج في متجر تاني بناخد صورته */
    fun picture(p: Product, g: List<Product>? = null): String? {
        if (p.store != "breadfast" && p.image != null) return p.image
        val r = g ?: groups[p.id] ?: fam[p.id] ?: offers[p.id] ?: emptyList()
        return listOf("hyperone", "spinneys", "carrefour", "talabat", "noon_minutes").firstNotNullOfOrNull { s -> r.firstOrNull { it.store == s && it.image?.startsWith("http") == true }?.image } ?: p.image
    }
    val unread get() = notes.count { !it.read }
    fun loadNotes() { notes = Disk.arr("notes").objs().mapNotNull { Note.of(it) } }
    fun readNotes() { if (unread == 0) return; loadNotes(); notes = notes.map { it.copy(read = true) }; Disk.put("notes", arr(notes.map { it.json() }).toString()) }
    fun clearNotes() { notes = emptyList(); Disk.put("notes", null) }

    // ── قايمة المشتريات
    fun saveList() { Disk.put("list", arr(list.map { it.json() }).toString()); acc.changed() }
    fun addToList(p: Product) {
        val i = list.indexOfFirst { l -> l.id == p.id || offers[l.id]?.any { it.id == p.id } == true }
        if (i >= 0) { list = list.toMutableList().also { it[i] = it[i].copy(qty = it[i].qty + 1, done = false) }; say("الكمية بقت ${list[i].qty} في قايمة المشتريات 🛒") }
        else { list = list + ListItem(p.copy(best = emptyList())); groups[p.id]?.takeIf { it.isNotEmpty() }?.let { offers = offers + (p.id to it) }; say("اتضاف لقايمة المشتريات 🛒"); main.launch { loadOffers(listOf(p.id)) } }
        saveList()
    }
    fun setQty(id: String, q: Int) { list = if (q < 1) list.filter { it.id != id } else list.map { if (it.id == id) it.copy(qty = q) else it }; if (q < 1) offers = offers - id; saveList() }
    fun toggleDone(id: String) { list = list.map { if (it.id == id) it.copy(done = !it.done) else it }; saveList() }
    suspend fun loadOffers(only: List<String>? = null, full: Boolean = false) {
        val ids = only ?: list.map { it.id }; if (ids.isEmpty()) return
        offers = offers + ((if (only != null) Watcher.families(ids, offers) else Watcher.current(ids, "offers", full)) ?: return)
        val one = ArrayList<ListItem>(); for (i in list) { val k = one.indexOfFirst { o -> offers[o.id]?.any { it.id == i.id } == true }; if (k >= 0) one[k] = one[k].copy(qty = one[k].qty + i.qty) else one.add(i) }
        if (one.size != list.size) { list = one; saveList() }
        val keep = list.map { it.id }.toSet(); offers = offers.filterKeys { it in keep }; Disk.put("offers", famJson(offers).toString())
    }

    // ── الحساب والتنقل
    val saved get() = Saved(favs, muted, bases, list)
    fun adopt(s: Saved) { favs = s.favs; muted = s.muted; bases = s.bases; list = s.list; val k = favs.map { it.id }.toSet(); val l = list.map { it.id }.toSet(); fam = fam.filterKeys { it in k }; offers = offers.filterKeys { it in l }; writeFavs(); Disk.put("list", arr(list.map { it.json() }).toString()) }
    private var toastJob: Job? = null
    fun say(t: String) { toast = t; toastJob?.cancel(); toastJob = main.launch { delay(2200); toast = null } }
    fun openDeals(make: (Filter) -> Filter = { it }) { var f = make(Filter(sort = defaultSort)); if (f.q.isNotEmpty() && f.sort == defaultSort) f = f.copy(sort = "rel"); filter = f; stacks[Tab.DEALS]!!.clear(); tab = Tab.DEALS }
    fun go(r: Route) { stacks[tab]!!.add(r) }
    fun back(): Boolean { val s = stacks[tab]!!; if (s.isNotEmpty()) { s.removeAt(s.size - 1); return true }; if (tab != Tab.HOME) { tab = Tab.HOME; return true }; return false }
    fun openItem(id: String) { loadNotes(); tab = Tab.MINE; stacks[Tab.MINE]!!.apply { clear(); add(Route.Item(id, null)) } }
}

// ═════ الحساب
data class AccUser(val id: Int, val name: String, val phone: String, val role: String) { val admin get() = role == "admin"; fun json() = J("id" to id, "name" to name, "phone" to phone, "role" to role)
    companion object { fun of(j: JSONObject?) = j?.str("name")?.let { AccUser(j.optInt("id"), it, j.str("phone") ?: "", j.str("role") ?: "user") } } }
data class AccMessage(val id: Int, val body: String, val at: Long?) { companion object { fun list(a: JSONArray?) = a.objs().mapNotNull { m -> m.str("body")?.let { AccMessage(m.optInt("id"), it, parseDate(m.str("at"))) } } } }
data class Pending(val kind: String, val phone: String, val code: String, val poll: String, val pick: Int, val until: Long) { val url get() = "https://t.me/${Acc.BOT}?start=app_$code"; fun json() = J("kind" to kind, "phone" to phone, "code" to code, "poll" to poll, "pick" to pick, "until" to until)
    companion object { fun of(j: JSONObject?) = j?.str("code")?.let { Pending(j.str("kind")!!, j.str("phone")!!, it, j.str("poll")!!, j.optInt("pick"), j.optLong("until")) } } }

object Acc {
    const val BOT = "AmazonEGOffersBot"
    const val OFFLINE = "تعذر الاتصال بالخادم. يُرجى التأكد من الإنترنت والمحاولة مرة أخرى."
    suspend fun call(fn: String, b: JSONObject = JSONObject()): JSONObject { if (BuildConfig.MOCK && AccMock.on) return AccMock.reply(fn, b); return JSONObject(API.get(API.SB + "rpc/acc_" + fn, true, b.toString())) }
    fun text(r: JSONObject): String = when (r.str("e")) {
        "bad" -> r.num("left")?.let { "رقم الموبايل أو رمز PIN غير صحيح. المحاولات المتبقية: ${it.toInt()}" } ?: "رقم الموبايل أو رمز PIN غير صحيح."
        "locked" -> "تم إيقاف المحاولات مؤقتاً لحماية الحساب. يُرجى المحاولة بعد ${(r.num("mins") ?: 15.0).toInt()} دقيقة."
        "suspended" -> "هذا الحساب موقوف. يُرجى التواصل مع الإدارة."; "slow" -> "عدد المحاولات كبير. يُرجى المحاولة لاحقاً."; "phone" -> "يُرجى كتابة رقم موبايل مصري صحيح من 11 رقماً."; "name" -> "يُرجى كتابة الاسم بشكل صحيح."
        "weak_pin" -> "رمز PIN سهل التخمين. يُرجى اختيار رمز آخر، وتجنب الأرقام المتكررة أو المتسلسلة."; "closed" -> "التسجيل مغلق حالياً. يُرجى المحاولة لاحقاً."; "expired" -> "انتهت صلاحية الطلب. يُرجى المحاولة مرة أخرى."; "auth" -> "انتهت الجلسة. يُرجى تسجيل الدخول مرة أخرى."
        "admin" -> "لا يمكن تنفيذ هذا الإجراء على حساب المدير."; "dup" -> "تم إرسال هذه الرسالة بالفعل منذ لحظات."; "body" -> "يُرجى كتابة نص الرسالة."; "way" -> "يُرجى اختيار طريقة الإرسال."; "gone" -> "هذا الحساب لم يعد موجوداً."; "sub_closed" -> "الاشتراك غير متاح حالياً. يُرجى المحاولة لاحقاً."; "sub_ref" -> "يُرجى كتابة رقم العملية أو الرقم المحوَّل منه."; "sub_wait" -> "لديك طلب قيد المراجعة بالفعل."
        "sub_days" -> "يُرجى كتابة عدد أيام من 1 إلى 3650."; "sub_limit" -> "يُرجى كتابة عدد من 1 إلى 1000، أو تركه فارغاً."; "sub_done" -> "تمت مراجعة هذا الطلب بالفعل."; "sub_cfg" -> "يُرجى كتابة السعر وبيانات التحويل أولاً."; "net" -> OFFLINE
        else -> "حدث خطأ مؤقت. يُرجى المحاولة مرة أخرى."
    }
    fun digits(s: String) = s.mapNotNull { c -> Character.digit(c, 10).takeIf { it >= 0 } }.joinToString("")
    fun phone(s: String): String { var d = digits(s); if (d.startsWith("0020")) d = d.drop(3) else if (d.startsWith("20") && d.length == 12) d = d.drop(1); return d.take(11) }
    fun validPhone(s: String) = Regex("^01[0125][0-9]{8}$").matches(s)
}

/** مفتاح الجلسة مشفر بمفتاح جوه Android Keystore بتاع الموبايل نفسه */
object Vault {
    private fun key(): SecretKey { val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }; (ks.getKey("session", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance("AES", "AndroidKeyStore").apply { init(KeyGenParameterSpec.Builder("session", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setBlockModes("GCM").setEncryptionPaddings("NoPadding").build()) }.generateKey() }
    fun read(): String? = runCatching { val j = Disk.obj("session") ?: return null; val c = Cipher.getInstance("AES/GCM/NoPadding"); c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, Base64.decode(j.str("i"), 0))); String(c.doFinal(Base64.decode(j.str("d"), 0))) }.getOrNull()
    fun write(s: String?) { if (s == null) { Disk.put("session", null); return }; runCatching { val c = Cipher.getInstance("AES/GCM/NoPadding"); c.init(Cipher.ENCRYPT_MODE, key()); Disk.put("session", J("i" to Base64.encodeToString(c.iv, 2), "d" to Base64.encodeToString(c.doFinal(s.toByteArray()), 2)).toString()) } }
}

class Account {
    var user by mutableStateOf<AccUser?>(null); var pending by mutableStateOf<Pending?>(null); var messages by mutableStateOf(listOf<AccMessage>())
    var ready = false
    var token: String? = null
        private set
    private var saving: Job? = null
    private var dirty: Boolean
        get() = Disk.raw("dirty") == "true"
        set(v) = Disk.put("dirty", v.toString())
    init { token = Vault.read(); if (token != null) user = AccUser.of(Disk.obj("user")); pending = Pending.of(Disk.obj("pending"))?.takeIf { it.until > System.currentTimeMillis() }; if (BuildConfig.MOCK && AccMock.on) mock() }
    fun mock() { token = AccMock.start?.let { "mock" }; user = AccMock.start; pending = null; messages = emptyList() }

    suspend fun call(fn: String, b: JSONObject = JSONObject()): JSONObject { val t = token ?: return J("ok" to false, "e" to "auth"); val r = Acc.call(fn, b.put("token", t)); if (r.str("e") == "auth" && token == t) drop(); return r }
    suspend fun admin(act: String, a: JSONObject = JSONObject()): JSONObject = runCatching { call("admin", J("act" to act, "a" to a)) }.getOrElse { J("ok" to false, "e" to "net") }
    private val device get() = "${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE}"
    suspend fun login(phone: String, pin: String): String? { val r = runCatching { Acc.call("login", J("phone" to phone, "pin" to pin, "device" to device)) }.getOrElse { return Acc.OFFLINE }; if (!r.optBoolean("ok")) return Acc.text(r); enter(r); return null }
    suspend fun start(kind: String, phone: String, pin: String, name: String = ""): String? {
        val r = runCatching { Acc.call("start", J("kind" to kind, "phone" to phone, "pin" to pin, "name" to name)) }.getOrElse { return Acc.OFFLINE }; if (!r.optBoolean("ok")) return Acc.text(r)
        val p = Pending(kind, phone, r.getString("code"), r.getString("poll"), r.optInt("pick"), System.currentTimeMillis() + r.optLong("ttl", 600) * 1000); pending = p; Disk.put("pending", p.json().toString()); return null
    }
    fun cancel() { pending = null; Disk.put("pending", null) }
    /** null = لسه مستني، نص = الطلب وقف والسبب */
    suspend fun poll(): String? {
        val p = pending ?: return null; val r = runCatching { Acc.call("poll", J("poll" to p.poll, "device" to device)) }.getOrNull() ?: return null; if (pending != p) return null
        if (!r.optBoolean("ok")) { cancel(); return Acc.text(r) }
        when (r.str("status")) {
            "ok" -> { enter(r); cancel(); return null }
            "mismatch" -> { cancel(); return "الرقم المسجل على تليجرام يختلف عن الرقم المكتوب. يُرجى كتابة نفس الرقم." }; "exists" -> { cancel(); return "هذا الرقم مسجل بالفعل. يمكنك تسجيل الدخول أو اختيار «نسيت رمز PIN»." }
            "none" -> { cancel(); return "لا يوجد حساب بهذا الرقم. يمكنك تسجيل حساب جديد." }; "wrong" -> { cancel(); return "الرقم المختار في تليجرام غير صحيح، وتم إلغاء الطلب." }
        }
        return null
    }
    private suspend fun enter(r: JSONObject) {
        val u = AccUser.of(r.obj("user")) ?: return; token = r.getString("token"); Vault.write(token); Disk.put("user", u.json().toString())
        val owner = Disk.raw("owner")?.toIntOrNull(); val remote = fetch()
        if (owner != null && owner != u.id) { app.adopt(remote ?: Saved()); listOf("marks", "notes", "marks_at", "msg_told", "msg_seen").forEach { Disk.put(it, null) }; Watcher.forget(); app.loadNotes(); dirty = false } else { if (remote != null) app.adopt(Saved.join(app.saved, remote)); dirty = true }
        Disk.put("owner", u.id.toString()); user = u; main.launch { push(); boot(); app.loadFam() }
    }
    fun drop() { token = null; Vault.write(null); user = null; messages = emptyList(); saving?.cancel(); app.stacks.values.forEach { it.clear() }; app.tab = Tab.HOME }
    suspend fun logout() { push(); token?.let { t -> runCatching { Acc.call("logout", J("token" to t)) } }; drop() }
    fun changed() { if (user == null) return; dirty = true; saving?.cancel(); saving = main.launch { delay(3000); push() } }
    suspend fun push() { if (!dirty || token == null) return; dirty = false; val r = runCatching { call("save", J("data" to app.saved.json())) }.getOrNull(); if (r?.optBoolean("ok") != true && r?.str("e") != "big") dirty = true }
    private suspend fun fetch(): Saved? = runCatching { call("load").obj("data")?.let { Saved.of(it) } }.getOrNull()
    suspend fun boot() {
        val r = runCatching { if (token == null) Acc.call("boot") else call("boot") }.getOrNull(); if (r == null) { ready = true; return }
        r.obj("config")?.let { app.overlay(it) }
        if (token != null) AccUser.of(r.obj("user"))?.let { user = it; Disk.put("user", it.json().toString()) }
        val last = Disk.raw("msg_seen")?.toIntOrNull() ?: 0; messages = AccMessage.list(r.optJSONArray("messages")).filter { it.id > last }; if (messages.isNotEmpty()) Notifier.told(messages); ready = true; if (token == null) return
        if (dirty) push() else r.str("data_at")?.let { at -> if (at != Disk.raw("data_at")) fetch()?.let { if (!dirty) { app.adopt(it); Disk.put("data_at", at) } } }
    }
    /** اللي اتقفل على الموبايل ده ميظهرش تاني، حتى لو النت قطع قبل ما السيرفر يعرف */
    suspend fun seen() { val l = messages.maxOfOrNull { it.id } ?: return; Disk.put("msg_seen", l.toString()); messages = emptyList(); Notifier.clearMessages(); runCatching { call("seen", J("last" to l)) } }
}

/** سيرفر وهمي لاختبار الشاشات في نسخة الاختبار بس */
object AccMock {
    var on = false; var mode = ""; var msg = false; private var polls = 0; private var tries = 0; private var off = false; private var fast = false; private var subReq = false; private var subCfg = J("on" to true, "price" to 50, "pay" to "فودافون كاش 01000000000"); private var sent = false; private val cfg = JSONObject()
    val start: AccUser? get() = if (mode == "out") null else AccUser(1, "يوسف", "01000000000", if (mode == "admin") "admin" else "user")
    private fun u() = J("id" to 7, "name" to "مستخدم تجريبي", "phone" to "01000004521", "role" to "user")
    private fun subNow() = J("active" to fast, "until" to if (fast) "2027-01-27T10:00:00+00:00" else null, "limit" to null, "used" to if (fast) 12 else 0)
    private fun speeds() = arr(listOf(Triple("hyperone", 11, true), Triple("breadfast", 55, true), Triple("noon_minutes", 217, true), Triple("talabat", 375, true), Triple("spinneys", 840, false)).map { J("store" to it.first, "secs" to it.second, "on" to it.third) })
    fun reply(fn: String, b: JSONObject): JSONObject {
        val a = b.obj("a") ?: JSONObject(); val now = java.time.Instant.now().toString()
        return when (fn) {
            "login" -> { tries++; if (b.str("pin") == "482915") J("ok" to true, "token" to "mock", "user" to u()) else J("ok" to false, "e" to "bad", "left" to 5 - tries) }
            "start" -> { polls = 0; J("ok" to true, "code" to "a".repeat(32), "poll" to "p", "pick" to 47, "ttl" to 600) }
            "poll" -> if (++polls < 3) J("ok" to true, "status" to "wait") else J("ok" to true, "status" to "ok", "token" to "mock", "user" to u())
            "boot", "inbox" -> J("ok" to true, "config" to JSONObject(cfg.toString()), "messages" to arr(if (msg) listOf(J("id" to 3, "body" to "خصومات نهاية الأسبوع بدأت الآن في كل المتاجر.", "at" to now)) else emptyList())).apply { if (!b.isNull("token")) put("user", start?.json() ?: u()) }
            "sub" -> { if (b.str("act") == "request") subReq = true else if (b.str("act") == "cancel") subReq = false; J("ok" to true, "sub" to subNow().put("open", true).put("price", 50).put("pay", "فودافون كاش 01000000000 باسم الإدارة").put("speed", speeds()).apply { if (subReq) put("req", J("state" to "new", "ref" to "01000004521", "at" to now)) }) }
            "admin" -> when (b.str("act")) {
                "stats" -> J("ok" to true, "subs" to 1, "users" to 3, "today" to 1, "active" to 2, "tracked" to 14, "notes" to 5)
                "users" -> J("ok" to true, "rows" to arr(listOf(J("id" to 7, "name" to "مستخدم تجريبي", "phone" to "010••••4521", "role" to "user", "suspended" to off, "created_at" to now), J("id" to 1, "name" to "يوسف", "phone" to "010••••0000", "role" to "admin", "suspended" to false, "created_at" to "2026-12-19T10:00:00+00:00"))))
                "user" -> J("ok" to true, "user" to u().put("suspended", off).put("sub", subNow()).put("created_at", now).put("seen_at", now).put("tracked", 12).put("devices", 1))
                "sub_set" -> { fast = true; J("ok" to true) }; "fast_off" -> { fast = false; J("ok" to true) }; "sub_ok" -> { fast = true; J("ok" to true) }; "sub_no" -> J("ok" to true); "sub_cfg" -> { subCfg = a; J("ok" to true) }
                "subs" -> J("ok" to true, "cfg" to subCfg, "speed" to speeds(), "members" to arr(listOf(J("id" to 1, "name" to "يوسف", "until" to null, "used" to 42))), "rows" to arr(listOf(J("id" to 2, "user_id" to 7, "name" to "مستخدم تجريبي", "phone" to "01000004521", "ref" to "01000004521", "price" to 50, "state" to if (fast) "ok" else "new", "at" to now)))); "suspend" -> { off = true; J("ok" to true) }; "resume" -> { off = false; J("ok" to true) }; "set" -> { cfg.put(a.getString("k"), a.opt("v")); J("ok" to true) }; "send" -> { sent = true; J("ok" to true, "queued" to 3) }
                "sent" -> J("ok" to true, "rows" to arr(if (sent) listOf(J("id" to 1, "body" to "رسالة", "at" to now, "tg" to true, "total" to 3, "sent" to 3, "failed" to 0)) else emptyList()))
                "log" -> J("ok" to true, "rows" to arr(listOf(J("by_name" to "يوسف", "what" to "suspend", "info" to "مستخدم تجريبي · 010••••4521", "at" to now), J("by_name" to "يوسف", "what" to "set", "info" to "stores · إخفاء كارفور", "at" to now)))); else -> J("ok" to true)
            }
            else -> J("ok" to true)
        }
    }
}
