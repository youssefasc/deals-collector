package eg.orood.app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.TimeUnit

data class Note(val kind: String, val src: String, val open: String, val title: String, val image: String?, val store: String, val from: String, val price: Double, val old: Double, val low: String? = null, val lowPrice: Double? = null, val at: Long = System.currentTimeMillis(), val read: Boolean = false, val id: String = UUID.randomUUID().toString()) {
    private fun shop(k: String) = AppState.base.firstOrNull { it.first == k }?.second ?: "متجر تاني"
    val head get() = when (kind) { "drop" -> "📉 السعر نزل ${money(old - price)} جنيه في ${shop(store)}"; "back" -> "📦 رجع متوفر في ${shop(store)}"; else -> "💡 أرخص في ${shop(store)} بـ ${money(old - price)} جنيه" }
    val sub get() = when (kind) {
        "drop" -> "بقى ${money(price)} ج بدل ${money(old)} ج" + (low?.let { if (it == store) " · أرخص متجر" else " · الأرخص ${shop(it)} ${money(lowPrice ?: 0.0)} ج" } ?: "")
        "back" -> if (old - price > 0.005) "بـ ${money(price)} ج، وكان ${money(old)} ج" else "بـ ${money(price)} ج"; else -> "${money(price)} ج بدل ${money(old)} ج في ${shop(from)}" }
    fun json() = J("kind" to kind, "src" to src, "open" to open, "title" to title, "image" to image, "store" to store, "from" to from, "price" to price, "old" to old, "low" to low, "lowPrice" to lowPrice, "at" to at, "read" to read, "id" to id)
    companion object { fun of(j: JSONObject) = j.str("src")?.let { Note(j.getString("kind"), it, j.getString("open"), j.getString("title"), j.str("image"), j.getString("store"), j.getString("from"), j.getDouble("price"), j.getDouble("old"), j.str("low"), j.num("lowPrice"), j.optLong("at"), j.optBoolean("read"), j.getString("id")) } }
}
data class Mark(val price: Double, val stock: Boolean, val stores: Map<String, Double>, val low: Double?, val lowStore: String?) {
    fun json() = J("price" to price, "stock" to stock, "stores" to JSONObject(stores as Map<*, *>), "low" to low, "lowStore" to lowStore)
    companion object { fun of(j: JSONObject) = Mark(j.optDouble("price"), j.optBoolean("stock"), j.obj("stores")?.let { s -> s.keys().asSequence().associateWith { s.optDouble(it) } } ?: emptyMap(), j.num("low"), j.str("lowStore")) }
}

/** نفس منطق نسخة الآيفون: أي نزول في أي متجر، ورجوع منتج خلصان، ومتجر تاني بقى أرخص */
object Watcher {
    private val lock = Mutex()
    fun base(f: Product, g: List<Product>): Double { val own = g.firstOrNull { it.id == f.id }?.price ?: f.price; return if (own < f.price - 0.005) f.price else minOf(f.price, g.filter(::stocked).minOfOrNull { it.price } ?: f.price) }
    fun merge(favs: List<Product>, fam: Map<String, List<Product>>, muted: Set<String>): Pair<List<Product>, Set<String>> {
        val out = ArrayList<Product>(); var m = muted
        for (f in favs) { val i = out.indexOfFirst { k -> k.id == f.id || fam[k.id]?.any { it.id == f.id } == true || fam[f.id]?.any { it.id == k.id } == true }
            if (i >= 0) { out[i] = out[i].copy(price = minOf(out[i].price, f.price)); if (f.id !in muted) m = m - out[i].id; if (f.id != out[i].id) m = m - f.id } else out.add(f) }
        return out to m
    }
    fun diff(favs: List<Product>, marks: Map<String, Mark>, fam: Map<String, List<Product>>, muted: Set<String> = emptySet(), past: List<Note> = emptyList()): Pair<List<Note>, Map<String, Mark>> {
        val ids = favs.map { it.id }.toSet(); val m = marks.filterKeys { it in ids }.toMutableMap(); val out = ArrayList<Note>()
        for (f in favs) {
            val g = fam[f.id]?.takeIf { it.isNotEmpty() } ?: continue; val w = m[f.id]; val av = g.filter(::stocked).sortedWith(compareBy({ it.price }, { it.store })); val seen = (w?.stores?.takeIf { it.isNotEmpty() } ?: mapOf(f.id to (w?.price ?: f.price))).toMutableMap()
            val b = av.firstOrNull(); if (b == null) { m[f.id] = Mark(w?.price ?: f.price, false, seen, w?.low, w?.lowStore); continue }
            fun note(k: String, x: Product, o: Double, from: String) = Note(k, f.id, x.id, f.title, if (f.store == "breadfast") g.firstOrNull { it.store != "breadfast" && it.image != null }?.image ?: f.image else f.image ?: x.image, x.store, from, x.price, o, if (g.size > 1) b.store else null, b.price)
            if (f.id !in muted) {
                val d = av.firstOrNull { (seen[it.id] ?: 0.0) - it.price > 0.005 }; val l = w?.low; val ls = w?.lowStore
                if (!(w?.stock ?: f.inStock)) out.add(note("back", b, seen[b.id] ?: b.price, b.store))
                else if (d != null) out.add(note("drop", d, seen[d.id]!!, d.store))
                else if (l != null && ls != null && ls != b.store && b.price < l - 0.005 && past.none { it.kind == "cheaper" && it.open == b.id && Math.abs(it.price - b.price) < 0.005 && System.currentTimeMillis() - it.at < 3 * 86400_000L }) out.add(note("cheaper", b, l, ls))
            }
            av.forEach { seen[it.id] = it.price }; m[f.id] = Mark(seen[f.id] ?: f.price, true, seen, b.price, b.store)
        }
        return out to m
    }
    suspend fun families(ids: List<String>, known: Map<String, List<Product>>): Map<String, List<Product>>? {
        val own = runCatching { ids.chunked(40).flatMap { API.products(it) }.associateBy { it.id } }.getOrElse { return null }
        val has = app.cmp.keys.ifEmpty { null } ?: bg { Disk.raw("cmp")?.let { AppState.cmpOf(it)?.keys } }; val live = Disk.arr("live")?.strs()?.toSet() ?: AppState.base.map { it.first }.toSet()
        val ask = ids.filter { has == null || it in has || (known[it]?.size ?: 0) > 1 }; val out = HashMap<String, List<Product>>()
        (ids - ask.toSet()).forEach { i -> own[i]?.let { out[i] = listOf(it) } }
        for (c in ask.chunked(6)) coroutineScope { c.map { i -> async { i to runCatching { API.compare(i) }.getOrNull() } }.map { it.await() } }.forEach { (i, r) -> if (r == null) failed = true else { val a = r.filter { it.store in live && it.id != i } + (own[i]?.let { listOf(it) } ?: r.filter { it.id == i }); if (a.isNotEmpty()) out[i] = a } }
        return out
    }
    private const val Q = 15 * 60_000L
    /** بداية فترة المتغيرات: متقربة لربع ساعة عشان كل الموبايلات تطلب نفس اللينك بالظبط ويترد عليها من التخزين */
    fun window(since: Long) = iso(Math.floorDiv(since - 10 * 60_000, Q) * Q)
    /** اللي اتغير في المتاجر دي من آخر مرة. الطلب واحد عند كل المستخدمين، فزيادة المستخدمين مبتزودش الضغط على السيرفر. null = الفترة كبيرة أو النت قطع */
    private suspend fun changes(stores: Set<String>, since: Long): Map<String, Product>? {
        val out = HashMap<String, Product>()
        for (s in stores) { var o = 0; while (true) { val r = runCatching { val t = API.site("/api/feed?p=" + API.enc("products?select=id,price,in_stock,last_seen&store=eq.$s&last_seen=gte.${window(since)}&order=last_seen.desc&limit=1000&offset=$o")); bg { JSONArray(t).products() } }.getOrElse { return null }
            r.forEach { if (it.id !in out) out[it.id] = it }; if (r.size < 1000) break; o += 1000; if (o >= 3000) return null } }
        return out
    }
    fun apply(known: List<Product>, ch: Map<String, Product>) = known.map { x -> ch[x.id]?.let { c -> x.copy(price = if (c.price > 0) c.price else x.price, inStock = c.inStock, lastSeen = c.lastSeen) } ?: x }
    /** أسعار المنتجات دي دلوقتي في كل المتاجر. مرة كل يوم بنسأل عن كل منتج لوحده، وباقي اليوم بنجيب المتغير بس. file: ملف منتجاتي (fam) أو القايمة (offers) */
    suspend fun current(ids: List<String>, file: String, full: Boolean = false): Map<String, List<Product>>? = gate.getValue(file).withLock {
        val now = System.currentTimeMillis(); val known = famOf(Disk.obj(file)); var out: Map<String, List<Product>>? = null
        fun at(k: String) = Disk.raw(k + "_" + file)?.toLongOrNull() ?: 0L
        val since = at("chg")
        if (since > 0 && ids.all { !known[it].isNullOrEmpty() } && now - at("full") in 0..(if (full) 60_000L else 86_400_000L)) {
            if (now - at("chk") in 0..120_000L) return known.filterKeys { it in ids }
            changes(ids.flatMap { known[it]!! }.map { it.store }.toSet(), since)?.let { ch -> ch.values.mapNotNull { parseDate(it.lastSeen) }.maxOrNull()?.let { if (it > since) Disk.put("chg_$file", it.toString()) }; out = ids.associateWith { apply(known[it]!!, ch) } }
        }
        if (out == null) {
            failed = false; out = families(ids, known) ?: return null
            if (!failed) { Disk.put("full_$file", now.toString()); Disk.put("chg_$file", (now + API.skew - 10 * 60_000).toString()) }
        }
        // اللي اتضاف أو اتشال أثناء الفحص مبنلمسوش
        withContext(Dispatchers.Main) {
            val have = if (file == "fam") app.favs.map { it.id }.toSet() else app.list.map { it.id }.toSet(); val mem = if (file == "fam") app.fam else app.offers; val all = (famOf(Disk.obj(file)) + mem + out!!).filterKeys { it in have }
            if (file == "fam") app.fam = all else app.offers = all; Disk.put(file, famJson(all).toString()); Disk.put("chk_$file", now.toString())
        }
        out
    }
    private val gate = mapOf("fam" to Mutex(), "offers" to Mutex())
    @Volatile private var failed = false
    fun forget() = listOf("full", "chg", "chk").forEach { k -> Disk.put(k + "_fam", null); Disk.put(k + "_offers", null) }
    suspend fun check(): Int = lock.withLock {
        val all = Disk.arr("favs").products(); if (all.isEmpty() || Disk.raw("alerts_on") == "false") return 0
        val fam = current(all.map { it.id }, "fam") ?: return -1
        val (favs, muted) = merge(all, fam, Disk.arr("muted").strs().toSet())
        val mj = Disk.obj("marks"); val (new, marks) = diff(favs, mj?.keys()?.asSequence()?.mapNotNull { k -> mj.obj(k)?.let { k to Mark.of(it) } }?.toMap() ?: emptyMap(), fam, muted, Disk.arr("notes").objs().mapNotNull { Note.of(it) })
        Disk.put("marks", JSONObject().apply { marks.forEach { (k, v) -> put(k, v.json()) } }.toString()); Disk.put("marks_at", System.currentTimeMillis().toString()); if (new.isEmpty()) return 0
        Disk.put("notes", arr((new.map { it.json() } + Disk.arr("notes").objs()).take(100)).toString())
        val each = if (new.size > 8) 7 else new.size; new.take(each).forEach { Notifier.price(it) }; if (new.size > each) Notifier.more(new.size - each)
        runCatching { Vault.read()?.let { Acc.call("count", J("token" to it, "n" to new.size)) } }
        return new.size
    }
    /** رسايل الإدارة: إشعار على الموبايل حتى والتطبيق مقفول */
    suspend fun inbox() { val t = acc.token ?: Vault.read() ?: return; val r = runCatching { Acc.call("inbox", J("token" to t)) }.getOrNull() ?: return; val told = Disk.raw("msg_told")?.toIntOrNull() ?: 0; val new = AccMessage.list(r.optJSONArray("messages")).filter { it.id > told }; new.forEach { Notifier.message(it) }; Notifier.told(new) }
    fun schedule() { runCatching { WorkManager.getInstance(ctx).enqueueUniquePeriodicWork("watch", ExistingPeriodicWorkPolicy.UPDATE, PeriodicWorkRequestBuilder<WatchWork>(15, TimeUnit.MINUTES).setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build()) } }
}
class WatchWork(c: Context, p: WorkerParameters) : CoroutineWorker(c, p) { override suspend fun doWork(): Result { runCatching { Watcher.inbox() }; runCatching { Watcher.check() }; runCatching { app.loadNotes() }; return Result.success() } }

object Notifier {
    private val nm get() = NotificationManagerCompat.from(ctx)
    fun allowed() = nm.areNotificationsEnabled()
    fun needAsk() = Build.VERSION.SDK_INT >= 33 && ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
    fun channels() { ctx.getSystemService(NotificationManager::class.java).apply { createNotificationChannel(NotificationChannel("price", "أسعار منتجاتي", NotificationManager.IMPORTANCE_HIGH)); createNotificationChannel(NotificationChannel("admin", "رسائل الإدارة", NotificationManager.IMPORTANCE_HIGH)) } }
    private fun open(uri: String) = PendingIntent.getActivity(ctx, uri.hashCode(), Intent(ctx, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse(uri)).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    private fun build(ch: String, t: String, b: String, uri: String) = NotificationCompat.Builder(ctx, ch).setSmallIcon(R.drawable.ic_bell).setColor(0xffe8501a.toInt()).setContentTitle(t).setContentText(b).setStyle(NotificationCompat.BigTextStyle().bigText(b)).setPriority(NotificationCompat.PRIORITY_HIGH).setAutoCancel(true).setContentIntent(open(uri))
    private fun show(tag: String, n: NotificationCompat.Builder) { if (allowed()) try { nm.notify(tag, 1, n.build()) } catch (_: SecurityException) {} }
    suspend fun price(n: Note) { val b = build("price", n.head, n.title + "\n" + n.sub, "orood://p/" + Uri.encode(n.open)); n.image?.let { ImageStore.load(it, 400) }?.let { b.setLargeIcon(it) }; show(n.kind + n.src, b) }
    fun more(k: Int) = show("more", build("price", "🔔 و$k إشعار تاني من منتجاتك", "افتح «منتجاتي» ← الإشعارات وشوفهم كلهم", "orood://notes"))
    fun message(m: AccMessage) = show("msg" + m.id, build("admin", "عروض متتفوتش", m.body, "orood://open"))
    fun told(l: List<AccMessage>) { val x = l.maxOfOrNull { it.id } ?: return; if (x > (Disk.raw("msg_told")?.toIntOrNull() ?: 0)) Disk.put("msg_told", x.toString()) }
    fun clearMessages() { runCatching { ctx.getSystemService(NotificationManager::class.java).activeNotifications.filter { it.tag?.startsWith("msg") == true }.forEach { nm.cancel(it.tag, it.id) } } }
}
