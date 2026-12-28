package eg.orood.app

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ListAlt
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import androidx.compose.ui.zIndex
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** لوحة التحكم: واحدة للآيفون والأندرويد. السيرفر بيرفض أي طلب من حساب مش مدير */
@Composable fun Frame(t: String, refresh: (suspend () -> Unit)? = null, bottom: (@Composable () -> Unit)? = null, c: LazyListScope.() -> Unit) = Column(Modifier.fillMaxSize().background(Bg).imePadding()) { NavHead(t); val pad = bar()
    Box(Modifier.weight(1f)) { val l: @Composable () -> Unit = { LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = if (bottom == null) pad else 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp), content = c) }; if (refresh != null) Refresh(refresh) { l() } else l() }
    if (bottom != null) Box(Modifier.fillMaxWidth().background(Bg).padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = pad)) { bottom() } }
@Composable fun Tag(t: String, bg: Color, fg: Color) = Box(Modifier.clip(CircleShape).background(bg).padding(horizontal = 9.dp, vertical = 1.dp)) { Tx(t, 11.5, X, fg, lines = 1) }
@Composable private fun StateTag(admin: Boolean, off: Boolean) = if (admin) Tag("مدير", Peach, Rust) else if (off) Tag("موقوف", Rose, Red) else Tag("نشط", Mint, Green)
fun JSONObject.err() = if (optBoolean("ok")) null else Acc.text(this)
@Composable fun H(t: String) = Tx(t, 16.0, K, m = Modifier.padding(top = 2.dp))
@Composable fun Switcher(t: String, sub: String = "", on: Boolean, set: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().clickable(onClickLabel = t) { set(!on) }.padding(horizontal = 14.dp, vertical = 6.dp).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Tx(t, 15.0, X); if (sub.isNotEmpty()) Tx(sub, 12.0, M, Mute) }; Switch(on, set, Modifier.semantics { contentDescription = t }, colors = SwitchDefaults.colors(checkedTrackColor = hex(0x0f9d58), checkedThumbColor = Color.White, uncheckedTrackColor = hex(0xcfd4dd), uncheckedThumbColor = Color.White, uncheckedBorderColor = Color.Transparent)) }
@Composable fun Area(v: String, hint: String, min: Int, max: Int, set: (String) -> Unit) = BasicTextField(v, set, Modifier.fillMaxWidth().semantics { contentDescription = hint }, textStyle = ty(15.5), minLines = min, maxLines = max, cursorBrush = SolidColor(Deep)) { f -> Box(Modifier.fillMaxWidth().box().padding(14.dp)) { if (v.isEmpty()) Tx(hint, 15.5, c = Mute); f() } }

@Composable fun AdminHome() { var s by remember { mutableStateOf<JSONObject?>(null) }; var err by remember { mutableStateOf<String?>(null) }; suspend fun load() { val r = acc.admin("stats"); err = r.err(); if (err == null) s = r }; LaunchedEffect(Unit) { load() }
    fun n(k: String) = s?.num(k)?.let { fmt(it) } ?: "—"
    Frame("لوحة التحكم", { load() }) { item { ErrorLine(err) }
        item { Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { listOf(listOf(Triple("المستخدمون", n("users"), "+${n("today")} اليوم"), Triple("نشط خلال 24 ساعة", n("active"), "")), listOf(Triple("منتجات متابَعة", n("tracked"), ""), Triple("إشعارات اليوم", n("notes"), ""))).forEach { r -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { r.forEach { (t, v, x) -> Column(Modifier.weight(1f).box().padding(horizontal = 14.dp, vertical = 10.dp)) { Fit(t, 12.5, c = Mute); Tx(v, 24.0, K); Tx(x.ifEmpty { " " }, 12.0, X, Green) } } } } } }
        item { Tx("الإدارة", 17.0, K) }
        item { Column(Modifier.box()) { listOf(listOf("users", "المستخدمون", "بحث وإيقاف وحذف") to Icons.Outlined.People, listOf("subs", "الاشتراكات", (s?.optInt("subs") ?: 0).let { if (it > 0) "طلبات جديدة: $it" else "الطلبات والمشتركون والسعر" }) to Icons.Outlined.Bolt, listOf("send", "إرسال رسالة", "إلى الجميع أو مستخدم محدد") to Icons.AutoMirrored.Outlined.Send, listOf("stores", "المتاجر والأقسام", "إظهار وإخفاء وترتيب") to Icons.Outlined.Storefront, listOf("products", "المنتجات", "إخفاء أو تمييز منتج") to Icons.Outlined.Inventory2, listOf("announce", "الإعلانات", "شريط أعلى الصفحة الرئيسية") to Icons.Outlined.Campaign, listOf("features", "المميزات والإعدادات", "تشغيل وإيقاف والصيانة") to Icons.Outlined.ToggleOn, listOf("collectors", "حالة الجوامع", "آخر تحديث لكل متجر") to Icons.Outlined.BarChart, listOf("log", "سجل العمليات", "كل تعديل تم من اللوحة") to Icons.AutoMirrored.Outlined.ListAlt).forEachIndexed { i, (x, ic) -> if (i > 0) Rule(); RowItem(ic, x[1], x[2]) { app.go(Route.Page(x[0])) } } } } } }
@Composable fun AdminPage(p: String) = when (p) { "users" -> Users(); "send" -> AdminSend(null); "stores" -> StoresAdmin(); "products" -> ProductsAdmin(); "announce" -> Announce(); "features" -> Features(); "collectors" -> Collectors(); "subs" -> SubsAdmin(); else -> LogPage() }

@Composable private fun Users() { var q by remember { mutableStateOf("") }; var f by remember { mutableStateOf("all") }; var rows by remember { mutableStateOf(listOf<JSONObject>()) }; var more by remember { mutableStateOf(false) }; var err by remember { mutableStateOf<String?>(null) }; var done by remember { mutableStateOf(false) }
    suspend fun load(o: Int) { val d = Acc.digits(q); val r = acc.admin("users", J("q" to if (d.length > 2) Acc.phone(q) else q, "f" to f, "o" to o)); done = true; err = r.err(); if (err != null) return; val n = r.optJSONArray("rows").objs(); rows = if (o == 0) n else rows + n.filter { a -> rows.none { it.optInt("id") == a.optInt("id") } }; more = n.size == 40 }
    LaunchedEffect(q, f) { if (q.isNotEmpty()) delay(350); load(0) }
    Frame("المستخدمون", { load(0) }) { item { SearchBox("بحث بالاسم أو رقم الموبايل", q, { q = it }) }; item { Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) { listOf("all" to "الكل", "active" to "نشط", "suspended" to "موقوف", "new" to "جديد").forEach { (k, t) -> Chip(t, f == k) { f = k } } } }; item { ErrorLine(err) }
        if (rows.isEmpty() && done && err == null) item { Empty("👤", "لا يوجد مستخدمون بهذا البحث") }
        if (rows.isNotEmpty()) item { Column(Modifier.box()) { rows.forEachIndexed { i, u -> if (i > 0) Rule(); Row(Modifier.fillMaxWidth().press { app.go(Route.User(u.optInt("id"))) }.padding(horizontal = 14.dp, vertical = 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Avatar(u.optString("name")); Column(Modifier.weight(1f)) { Tx(u.optString("name"), 15.0, X, lines = 1); Tx("\u2066${u.optString("phone")}\u2069 · انضم ${ago(parseDate(u.str("created_at")))}", 12.0, M, Mute, lines = 1) }; StateTag(u.optString("role") == "admin", u.optBoolean("suspended")) } } } }
        if (more) item { Link("عرض المزيد") { main.launch { load(rows.size) } } } } }

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun AdminUser(id: Int) { var j by remember { mutableStateOf<JSONObject?>(null) }; var err by remember { mutableStateOf<String?>(null) }; var ask by remember { mutableStateOf<Triple<String, String, String>?>(null) }; var subs by remember { mutableStateOf(false) }
    suspend fun load() { val r = acc.admin("user", J("id" to id)); err = r.err(); r.obj("user")?.let { j = it } }; LaunchedEffect(id) { load() }
    fun run(a: String) = main.launch { val r = acc.admin(a, J("id" to id)); err = r.err(); if (err == null) { app.say("تم التنفيذ"); if (a == "delete") app.back() else load() } }
    Frame("بيانات المستخدم", { load() }) { item { ErrorLine(err) }; val u = j; if (u == null) { if (err == null) item { Box(Modifier.fillMaxWidth().padding(60.dp), Alignment.Center) { CircularProgressIndicator(color = Deep) } }; return@Frame }
        val admin = u.optString("role") == "admin"; val off = u.optBoolean("suspended"); val name = u.optString("name")
        item { Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) { Avatar(name, 62); Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { Tx(name, 20.0, K); StateTag(admin, off) } } }
        item { Column(Modifier.box()) { listOf("رقم الموبايل" to "\u2066${u.optString("phone")}\u2069", "تليجرام" to "مؤكَّد", "تاريخ التسجيل" to (parseDate(u.str("created_at"))?.let { day(it) } ?: "—"), "آخر دخول" to ago(parseDate(u.str("seen_at"))), "المنتجات المتابَعة" to "${u.optInt("tracked")}", "الأجهزة" to "${u.optInt("devices")}").forEachIndexed { i, (k, v) -> if (i > 0) Rule(); Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) { Tx(k, 14.5, m = Modifier.weight(1f)); SelectionContainer { Tx(v, 14.5, K) } } } } }
        item { Tx("الإجراءات", 17.0, K) }
        item { Column(Modifier.box()) { RowItem(Icons.AutoMirrored.Outlined.Send, "إرسال رسالة") { app.go(Route.Send(id, name)) }; Rule()
            RowItem(Icons.Outlined.Bolt, "الاشتراك في التتبع السريع", SubInfo(u.obj("sub")).state) { subs = true }; Rule()
            RowItem(Icons.Outlined.PhonelinkErase, "تسجيل الخروج من كل الأجهزة") { ask = Triple("logout", "تسجيل الخروج من كل الأجهزة", "سيحتاج المستخدم إلى تسجيل الدخول مرة أخرى.") }
            if (!admin) { Rule(); if (off) RowItem(Icons.Outlined.CheckCircle, "إلغاء إيقاف الحساب") { ask = Triple("resume", "إلغاء إيقاف الحساب", "سيتمكن المستخدم من تسجيل الدخول مرة أخرى.") } else RowItem(Icons.Outlined.Block, "إيقاف الحساب") { ask = Triple("suspend", "إيقاف الحساب", "سيتم إخراج المستخدم ومنعه من الدخول، ويمكن إلغاء الإيقاف لاحقاً.") } } } }
        if (!admin) item { Box(Modifier.fillMaxWidth().press { ask = Triple("delete", "حذف الحساب نهائياً", "سيتم حذف حساب «$name» وكل بياناته، ولا يمكن التراجع عن ذلك.") }.box(15, line = hex(0xf3c4bf), w = 2.0).height(52.dp), Alignment.Center) { Tx("حذف الحساب نهائياً", 16.0, K, Red) } } }
    ask?.let { a -> Ask(a.second, a.third, "تأكيد", a.first != "resume", { ask = null }) { run(a.first) } }
    val u = j; if (subs && u != null) ModalBottomSheet({ subs = false }, sheetState = rememberModalBottomSheetState(true), containerColor = Bg) { SubEdit(id, u.optString("name"), SubInfo(u.obj("sub"))) { subs = false; main.launch { load() } } } }
fun day(t: Long) = SimpleDateFormat("d MMMM yyyy", Locale("ar", "EG", "").let { Locale.Builder().setLocale(it).setExtension('u', "nu-latn").build() }).format(Date(t)).map { c -> if (Character.isDigit(c)) '0' + Character.digit(c, 10) else c }.joinToString("")

@Composable fun AdminSend(to: Pair<Int, String>?) { var body by remember { mutableStateOf("") }; var inApp by remember { mutableStateOf(true) }; var tg by remember { mutableStateOf(true) }; var ask by remember { mutableStateOf(false) }; var busy by remember { mutableStateOf(false) }; var err by remember { mutableStateOf<String?>(null) }; var users by remember { mutableIntStateOf(0) }; var sent by remember { mutableStateOf(listOf<JSONObject>()) }
    suspend fun list() { sent = acc.admin("sent").optJSONArray("rows").objs() }; LaunchedEffect(Unit) { if (to == null) users = acc.admin("stats").optInt("users"); list() }
    Frame("إرسال رسالة", { list() }) { item { Column(Modifier.fillMaxWidth().box().padding(14.dp)) { Tx("المستلمون", 13.0, c = Mute); Tx(to?.second ?: "جميع المستخدمين ($users)", 17.0, K) } }; if (to == null) item { Tx("لإرسال رسالة إلى مستخدم محدد، افتح صفحته من قائمة المستخدمين.", 12.5, M, Mute) }
        item { H("نص الرسالة") }; item { Area(body, "اكتب الرسالة هنا", 4, 12) { body = it.take(3000) } }; item { H("طريقة الإرسال") }
        item { Column(Modifier.box()) { Switcher("داخل التطبيق", "إشعار على الموبايل، وتظهر عند فتح التطبيق", inApp) { inApp = it }; Rule(); Switcher("تليجرام", "من بوت عروض متتفوتش", tg) { tg = it } } }; item { ErrorLine(err) }
        item { BigButton("معاينة وإرسال", busy) { err = if (body.trim().length < 2) Acc.text(J("e" to "body")) else if (!inApp && !tg) Acc.text(J("e" to "way")) else null; if (err == null) ask = true } }
        if (sent.isNotEmpty()) { item { H("آخر الرسائل") }; item { Column(Modifier.box()) { sent.forEachIndexed { i, m -> if (i > 0) Rule(); Column(Modifier.fillMaxWidth().padding(12.dp), Arrangement.spacedBy(2.dp)) { Tx(m.optString("body"), 14.0, lines = 2); Tx(listOfNotNull(m.str("to_name") ?: "الجميع", ago(parseDate(m.str("at"))), if (m.optBoolean("tg")) "تليجرام: ${m.optInt("sent")} من ${m.optInt("total")}" else null, if (m.optInt("failed") > 0) "لم تصل: ${m.optInt("failed")}" else null).joinToString(" · "), 12.0, M, Mute) } } } } } }
    if (ask) Ask("إرسال إلى ${to?.second ?: "$users مستخدم"}؟", body.trim() + "\n\n" + listOfNotNull(if (inApp) "داخل التطبيق" else null, if (tg) "تليجرام" else null).joinToString(" + "), "إرسال", false, { ask = false }) { busy = true; main.launch { val r = acc.admin("send", J("body" to body, "in_app" to inApp, "tg" to tg, "to" to to?.first)); busy = false; err = r.err(); if (err == null) { body = ""; app.say("تم إرسال الرسالة"); list(); if (inApp) { delay(2000); acc.boot() } } } } }

/** حفظ إعداد واحد وتطبيقه على طول */
private suspend fun put(k: String, v: Any?, note: String): String? { val r = acc.admin("set", J("k" to k, "v" to v, "note" to note)); r.err()?.let { return it }; val o = JSONObject(app.over.toString()); if (v == null) o.remove(k) else o.put(k, v); app.overlay(o); return null }

private data class It(val id: String, val name: String, val icon: String, val on: Boolean)
@Composable private fun StoresAdmin() { var tab by remember { mutableIntStateOf(0) }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }
    var stores by remember { mutableStateOf(app.siteStores.map { It(it.id, it.name, "", app.over.obj("stores")?.obj(it.id)?.optBoolean("hidden") != true) }) }; var cats by remember { val h = app.over.obj("cats")?.optJSONArray("hidden").strs(); mutableStateOf(app.siteCats.drop(1).map { It(it.id, it.name, it.icon, it.id !in h) }) }
    val rows = if (tab == 0) stores else cats; fun set(l: List<It>) { if (tab == 0) stores = l else cats = l }; val hgt = 66.dp; var drag by remember { mutableStateOf<String?>(null) }; var dy by remember { mutableFloatStateOf(0f) }; val px = with(androidx.compose.ui.platform.LocalDensity.current) { hgt.toPx() }; val cur by rememberUpdatedState(rows)
    Frame("المتاجر والأقسام", bottom = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { ErrorLine(err); BigButton("حفظ التغييرات", busy) { if (stores.none { it.on }) { err = "يجب إبقاء متجر واحد ظاهراً على الأقل."; return@BigButton }; busy = true; main.launch {
        err = if (tab == 0) put("stores", JSONObject().apply { stores.forEachIndexed { i, s -> put(s.id, J("order" to i, "hidden" to !s.on)) } }, stores.filter { !it.on }.joinToString("، ") { "إخفاء " + it.name }) else put("cats", J("order" to arr(cats.map { it.id }), "hidden" to arr(cats.filter { !it.on }.map { it.id })), cats.filter { !it.on }.joinToString("، ") { "إخفاء " + it.name }); busy = false; if (err == null) app.say("تم الحفظ") } } } }) {
        item { Row(Modifier.fillMaxWidth().box(12, hex(0xe6e8ed), null).padding(3.dp)) { listOf("المتاجر", "الأقسام").forEachIndexed { i, t -> Box(Modifier.weight(1f).press { tab = i }.clip(RoundedCornerShape(10.dp)).background(if (tab == i) Color.White else Color.Transparent).height(38.dp), Alignment.Center) { Tx(t, 14.0, X) } } } }
        item { Column(Modifier.box()) { rows.forEach { x -> key(x.id) { val me = drag == x.id; Row(Modifier.fillMaxWidth().zIndex(if (me) 1f else 0f).graphicsLayer { translationY = if (me) dy else 0f }.background(if (me) hex(0xfff7f2) else Color.White).height(hgt).padding(start = 14.dp, end = 4.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { if (x.icon.isEmpty()) StoreLogo(app.store(x.id), 34) else Text(x.icon, fontSize = 24.sp); Box(Modifier.weight(1f)) { Switcher(x.name, if (x.on) "ظاهر في التطبيق" else "مخفي من التطبيق", x.on) { v -> set(rows.map { if (it.id == x.id) it.copy(on = v) else it }) } }
            Box(Modifier.size(44.dp).semantics { contentDescription = "ترتيب ${x.name}" }.pointerInput(x.id, tab) { detectVerticalDragGestures({ drag = x.id; dy = 0f }, { drag = null; dy = 0f }, { drag = null; dy = 0f }) { c, d -> c.consume(); dy += d; val i = cur.indexOfFirst { it.id == x.id }; val to = if (dy > px / 2 && i < cur.size - 1) i + 1 else if (dy < -px / 2 && i > 0) i - 1 else i; if (to != i) { set(cur.toMutableList().apply { add(to, removeAt(i)) }); dy += if (to > i) -px else px } } }, Alignment.Center) { Ic(Icons.Rounded.DragHandle, 24, hex(0x9ca3af)) } } } } } }
        item { Tx("اسحب من العلامة الجانبية لتغيير الترتيب. التغييرات تخص التطبيق فقط، والموقع لا يتأثر.", 12.5, M, Mute) } } }

@Composable private fun ProductsAdmin() { var q by remember { mutableStateOf("") }; var rows by remember { mutableStateOf(listOf<Product>()) }; var err by remember { mutableStateOf<String?>(null) }
    fun list(k: String) = app.over.obj("products")?.optJSONArray(k).objs().mapNotNull { a -> a.str("id")?.let { it to (a.str("title") ?: it) } }
    fun flip(k: String, id: String, title: String) = main.launch { val v = mapOf("pinned" to list("pinned").toMutableList(), "hidden" to list("hidden").toMutableList()); val had = v[k]!!.any { it.first == id }; v.values.forEach { l -> l.removeAll { it.first == id } }; if (!had) v[k]!!.add(0, id to title.take(80))
        if (v[k]!!.size > if (k == "pinned") 20 else 300) { err = if (k == "pinned") "الحد الأقصى 20 منتجاً مميزاً." else "الحد الأقصى 300 منتج مخفي."; return@launch }
        err = put("products", JSONObject().apply { v.forEach { (a, l) -> put(a, arr(l.map { J("id" to it.first, "title" to it.second) })) } }, (if (had) "إلغاء " else "") + (if (k == "pinned") "تمييز: " else "إخفاء: ") + title); if (err == null) { app.say("تم الحفظ"); if (k == "hidden" && !had) rows = rows.filter { it.id != id }; app.loadPinned() } }
    LaunchedEffect(q) { val s = q.trim(); if (s.length < 2) { rows = emptyList(); return@LaunchedEffect }; delay(350); try { rows = API.feed("search?q=${API.enc(s)}&sort=rel&limit=20&offset=0"); err = null } catch (e: java.io.IOException) { err = Acc.OFFLINE } }
    @Composable fun Btn(i: ImageVector, t: String, f: () -> Unit) = Box(Modifier.press(t, f = f).size(44.dp).clip(CircleShape).background(Peach), Alignment.Center) { Ic(i, 20, Rust) }
    Frame("المنتجات") { item { SearchBox("بحث باسم المنتج", q, { q = it }) }; item { ErrorLine(err) }
        items(rows, { it.id }) { p -> Row(Modifier.fillMaxWidth().box().padding(10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Pic(app.picture(p), Modifier.size(52.dp), size = 24); Column(Modifier.weight(1f)) { Tx(p.title, 13.0, lines = 2); Tx("${app.store(p.store).name} · ${money(p.price)} ج", 12.0, M, Mute) }; Btn(Icons.Rounded.StarOutline, "تمييز") { flip("pinned", p.id, p.title) }; Btn(Icons.Outlined.VisibilityOff, "إخفاء") { flip("hidden", p.id, p.title) } } }
        listOf(Triple("pinned", "المنتجات المميزة", "تظهر في صف أعلى الصفحة الرئيسية"), Triple("hidden", "المنتجات المخفية", "لا تظهر في التطبيق")).forEach { (k, t, s) -> val l = list(k); item { H("$t (${l.size})") }
            item { if (l.isEmpty()) Tx(s, 13.0, M, Mute) else Column(Modifier.box()) { l.forEachIndexed { i, x -> if (i > 0) Rule(); Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) { Tx(x.second, 13.5, lines = 2, m = Modifier.weight(1f)); Box(Modifier.press("إلغاء ${x.second}") { flip(k, x.first, x.second) }.size(56.dp, 44.dp), Alignment.Center) { Tx("إلغاء", 13.0, X, Red) } } } } } } } }

@Composable private fun Announce() { val a = app.over.obj("announcement"); var on by remember { mutableStateOf(a?.optBoolean("on") ?: false) }; var text by remember { mutableStateOf(a?.str("text") ?: "") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }
    Frame("الإعلانات") { item { Column(Modifier.box()) { Switcher("إظهار الإعلان", "شريط أعلى الصفحة الرئيسية", on) { on = it } } }; item { H("نص الإعلان") }; item { Area(text, "اكتب الإعلان هنا", 2, 4) { text = it.take(200) } }
        if (on && text.isNotBlank()) { item { H("معاينة") }; item { Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Brand).padding(vertical = 7.dp, horizontal = 8.dp), Alignment.Center) { Tx(text, 13.0, c = Color.White, center = true) } } }; item { ErrorLine(err) }
        item { BigButton("حفظ التغييرات", busy) { if (on && text.isBlank()) { err = "يُرجى كتابة نص الإعلان."; return@BigButton }; busy = true; main.launch { err = put("announcement", J("on" to on, "text" to text), if (on) text else "إيقاف"); busy = false; if (err == null) app.say("تم الحفظ") } } } } }

private val feats = listOf("signup" to "تسجيل حسابات جديدة", "list" to "قائمة المشتريات", "alerts" to "إشعارات الأسعار", "compare" to "مقارنة المتاجر")
@Composable private fun Features() { val m0 = app.over.obj("maintenance"); var f by remember { mutableStateOf(feats.associate { it.first to app.feature(it.first) }) }; var disc by remember { mutableIntStateOf(app.minDiscount) }; var sort by remember { mutableStateOf(app.defaultSort) }; var maint by remember { mutableStateOf(m0?.optBoolean("on") ?: false) }; var mt by remember { mutableStateOf(m0?.str("text") ?: "") }; var minv by remember { mutableStateOf(app.over.str("min_version") ?: "") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; var ask by remember { mutableStateOf(false) }
    suspend fun save(): String? { val o = app.over.obj("maintenance")
        if (feats.any { app.feature(it.first) != f[it.first] }) put("features", JSONObject(f as Map<*, *>), feats.filter { f[it.first] == false }.joinToString("، ") { "إيقاف " + it.second })?.let { return it }
        if (disc != app.minDiscount) put("min_discount", disc, "$disc%")?.let { return it }; if (sort != app.defaultSort) put("default_sort", sort, sort)?.let { return it }
        if (maint != (o?.optBoolean("on") ?: false) || (maint && mt != (o?.str("text") ?: ""))) put("maintenance", J("on" to maint, "text" to mt), if (maint) "تشغيل" else "إيقاف")?.let { return it }
        val v = minv.trim(); if (v != (app.over.str("min_version") ?: "")) put("min_version", v.ifEmpty { null }, v.ifEmpty { "إلغاء" })?.let { return it }; app.say("تم الحفظ"); return null }
    fun run() { busy = true; main.launch { err = save(); busy = false } }
    Frame("المميزات والإعدادات") { item { Column(Modifier.box()) { feats.forEachIndexed { i, (k, t) -> if (i > 0) Rule(); Switcher(t, "", f[k] ?: true) { f = f + (k to it) } } } }; item { H("العرض") }
        item { Column(Modifier.box()) { Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 54.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Tx("أقل نسبة خصم", 15.0, X, m = Modifier.weight(1f)); Tx("$disc%", 15.0, K); Box(Modifier.press("تقليل النسبة") { disc = maxOf(0, disc - 5) }.size(44.dp), Alignment.Center) { Ic(Icons.Rounded.RemoveCircleOutline, 26, Rust) }; Box(Modifier.press("زيادة النسبة") { disc = minOf(80, disc + 5) }.size(44.dp), Alignment.Center) { Ic(Icons.Rounded.AddCircleOutline, 26, Rust) } }; Rule()
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Tx("الترتيب الافتراضي", 15.0, X); SortMenu(sort, allSorts, Modifier.weight(1f)) { sort = it } } } }; item { H("التشغيل") }
        item { Column(Modifier.box()) { Switcher("وضع الصيانة", "يغلق التطبيق برسالة، ما عدا المدير", maint) { maint = it }; if (maint) Box(Modifier.padding(horizontal = 14.dp, vertical = 6.dp)) { Area(mt, "رسالة الصيانة (اختياري)", 1, 3) { mt = it.take(200) } }; Rule()
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 58.dp), verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Tx("إلزام التحديث", 15.0, X); Tx("أقل نسخة مسموح بها. نسختك ${BuildConfig.VERSION_NAME}", 12.0, M, Mute) }; CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides LayoutDirection.Ltr) { BasicTextField(minv, { minv = it.filter { c -> c.isDigit() || c == '.' }.take(8) }, Modifier.width(90.dp).semantics { contentDescription = "أقل نسخة" }, textStyle = ty(15.0, K), singleLine = true, cursorBrush = SolidColor(Deep), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)) { x -> Box(Modifier.box(10, Bg, null).height(44.dp).padding(horizontal = 10.dp), Alignment.CenterStart) { if (minv.isEmpty()) Tx("بدون", 15.0, c = Mute); x() } } } } } }
        item { ErrorLine(err) }; item { BigButton("حفظ التغييرات", busy) { err = null; val v = minv.trim(); if (v.isNotEmpty() && !Regex("^[0-9]+(\\.[0-9]+){1,2}$").matches(v)) err = "يُرجى كتابة رقم النسخة بهذا الشكل: 1.3.0" else if (v.isNotEmpty() && newer(v, BuildConfig.VERSION_NAME)) err = "لا يمكن إلزام المستخدمين بنسخة أحدث من نسختك الحالية." else if (maint) ask = true else run() } } }
    if (ask) Ask("تشغيل وضع الصيانة؟", "لن يتمكن أي مستخدم من استخدام التطبيق حتى إيقافه.", "تشغيل", true, { ask = false }) { run() } }

@Composable private fun Collectors() { var amz by remember { mutableStateOf<Double?>(null) }; suspend fun load() { app.loadChecked(); runCatching { amz = JSONObject(API.site("/api/amazon-api?browse=1")).obj("saved")?.num("products") } }; LaunchedEffect(Unit) { load() }
    Frame("حالة الجوامع", { load() }) { item { Column(Modifier.box()) { app.siteStores.forEach { s -> val at = app.checked[s.id]; val late = at == null || System.currentTimeMillis() - at > 2 * 86400_000L; Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 60.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { StoreLogo(s, 34); Column(Modifier.weight(1f)) { Tx(s.name, 15.0, X); Tx("${fmt(app.home?.obj("all_counts")?.num(s.id) ?: 0.0)} منتج · ${fmt(app.home?.obj("counts")?.num(s.id) ?: 0.0)} عرض", 12.0, M, Mute) }; Column(horizontalAlignment = Alignment.End) { Tag(if (late) "متأخر" else "يعمل", if (late) hex(0xfff4d6) else Mint, if (late) hex(0x8a4b00) else Green); Tx(at?.let { ago(it) } ?: "—", 11.5, M, Mute) } }; Rule() }
        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 60.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Box(Modifier.size(34.dp), Alignment.Center) { Ic(Icons.Outlined.ShoppingCart, 24) }; Column(Modifier.weight(1f)) { Tx("أمازون", 15.0, X); Tx("للقناة وتطبيق تليجرام", 12.0, M, Mute) }; Tx(amz?.let { fmt(it) + " منتج" } ?: "—", 14.0, K) } } }
        item { Tx("الوقت الظاهر هو وقت أقدم سعر تم التأكد منه في المتجر، وليس آخر منتج تم تحديثه. اسحب لأسفل للتحديث.", 12.5, M, Mute) } } }

private val acts = mapOf("suspend" to "إيقاف حساب", "resume" to "إلغاء إيقاف حساب", "logout" to "تسجيل خروج من كل الأجهزة", "fast_on" to "تفعيل اشتراك", "fast_off" to "إلغاء اشتراك", "sub_set" to "تفعيل اشتراك", "sub_ok" to "الموافقة على اشتراك", "sub_no" to "رفض طلب اشتراك", "delete" to "حذف حساب", "send" to "إرسال رسالة", "set" to "تعديل إعدادات")
private val keys = mapOf("stores" to "المتاجر", "cats" to "الأقسام", "products" to "المنتجات", "announcement" to "الإعلان", "maintenance" to "الصيانة", "min_version" to "إلزام التحديث", "min_discount" to "أقل نسبة خصم", "default_sort" to "الترتيب", "features" to "المميزات", "sub" to "الاشتراك")
@Composable private fun LogPage() { var rows by remember { mutableStateOf(listOf<JSONObject>()) }; var err by remember { mutableStateOf<String?>(null) }; var done by remember { mutableStateOf(false) }; suspend fun load() { val r = acc.admin("log"); done = true; err = r.err(); if (err == null) rows = r.optJSONArray("rows").objs() }; LaunchedEffect(Unit) { load() }
    fun info(r: JSONObject): String { val i = (r.str("info") ?: "").replace(Regex("([0-9]{3}••••[0-9]{4})"), "\u2066$1\u2069"); if (r.str("what") != "set") return i; val p = i.split(" · "); return (listOf(keys[p[0]] ?: p[0]) + p.drop(1)).filter { it.isNotEmpty() }.joinToString(" · ") }
    Frame("سجل العمليات", { load() }) { item { ErrorLine(err) }; if (rows.isEmpty() && done && err == null) item { Empty("🗒️", "لا توجد عمليات مسجلة") }; if (rows.isNotEmpty()) item { Column(Modifier.box()) { rows.forEachIndexed { i, r -> if (i > 0) Rule(); Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)) { Tx(acts[r.str("what")] ?: "", 14.5, X); Tx(info(r), 13.0, M, lines = 2); Tx("${r.str("by_name") ?: ""} · ${ago(parseDate(r.str("at")))}", 12.0, M, Mute) } } } } } }
