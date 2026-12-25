package eg.orood.app

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.*
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private val STAT = 16.dp
// ═════ الرئيسية
@Composable fun HomeScreen() = Refresh({ acc.boot(); app.refresh() }) {
    val st = rememberLazyListState(); val up = (56 + (androidx.compose.ui.platform.LocalDensity.current.fontScale - 1).coerceAtLeast(0f) * 50).toInt()
    LazyColumn(Modifier.fillMaxSize().background(Bg), st, PaddingValues(bottom = bar())) {
        item { Box { TopBar(up); Stats(Modifier.align(Alignment.BottomCenter).padding(horizontal = 16.dp).offset(y = 38.dp)) }; Spacer(Modifier.height(38.dp)) }
        if (app.failed && app.home == null) item { Empty("📡", "مفيش اتصال بالإنترنت", "جرّب تاني") { main.launch { app.refresh() } } }
        item { Tx("المتاجر", 19.0, K, m = Modifier.padding(start = 16.dp, end = 16.dp, top = 22.dp, bottom = 10.dp)); StoreGrid() }
        if (app.pinned.isNotEmpty()) item { Tx("⭐ منتجات مميزة", 19.0, K, m = Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 6.dp)); Rail(app.pinned) }
        item { Sec("عروض سوبر ماركت متتفوتش", null, "الكل") { app.go(Route.Market) }; Rail(remember(app.market) { marketSort(app.market, "pct") }) }
        item { Sec("🔥 أفضل عروض النهارده", "أقوى اللقطات النهارده من كل متجر", "شوف الكل") { app.openDeals { it.copy(type = "disc") } }; Rail(app.best) }
        item { Sec("🏷️ أعلى الخصومات", "أكبر نسبة خصم دلوقتي من كل المتاجر", "شوف الكل") { app.openDeals { it.copy(type = "disc", sort = "pct") } }; Rail(app.disc) }
        item { Sec("💸 أرخص المنتجات", "منتجات سعرها دلوقتي أقل سعر سجلناه ليها", "شوف الكل") { app.openDeals { it.copy(type = "lowest") } }; Rail(app.lowest) }
        item { Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 26.dp, bottom = 16.dp).fillMaxWidth().press { openUrl(app.channel) }.clip(RoundedCornerShape(20.dp)).background(Brush.horizontalGradient(listOf(hex(0x1868a0), hex(0x1c86ba)))).padding(14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Text("📢", fontSize = 28.sp); Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Tx("انضم لقناة التليجرام — أهم حاجة!", 15.0, K, Color.White); Tx("أقوى اللقطات بتوصلك أول بأول قبل ما تخلص", 12.5, c = Color.White) }; Box(Modifier.clip(RoundedCornerShape(12.dp)).background(Color.White).padding(horizontal = 12.dp, vertical = 6.dp)) { Tx("انضم", 13.0, K, hex(0x1b6fa8)) } } }
        item { Column(Modifier.padding(horizontal = 16.dp), Arrangement.spacedBy(12.dp)) { Tx("إزاي بنشتغل؟", 19.0, K)
            listOf(Triple("⏰", "بنتابع على طول", "بنقرا أسعار آلاف المنتجات من المتاجر المصرية كذا مرة في اليوم."), Triple("🔎", "بنكشف الخصم الوهمي", "بنقارن سعر المنتج بتاريخه، ولو الخصم متضخم بنعلّم عليه."), Triple("💸", "إنت بتوفّر", "تعرف إيه اللي نزل سعره دلوقتي وتشتري في الوقت الصح.")).forEach { (i, t, s) -> Row(Modifier.fillMaxWidth().box(line = Line).padding(16.dp), Arrangement.spacedBy(12.dp)) { Text(i, fontSize = 28.sp); Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Tx(t, 16.0, K); Tx(s, 13.5, M, Mute) } } } } }
        item { Tx("الأسعار متاخدة من موقع أو تطبيق كل متجر، وممكن تختلف حسب الفرع أو تتغير خلال اليوم. عروض متتفوتش مش تابع لأي متجر. اتأكد دايماً من السعر قبل ما تدفع.", 12.5, M, Mute, Modifier.padding(horizontal = 16.dp, vertical = 24.dp)) }
    }
    TopShade(st)
}
@Composable private fun Stats(m: Modifier) { val h = app.home; val all = h?.num("all_total") ?: 0.0
    Row(m.fillMaxWidth().box(22, line = hex(0xece5da)).padding(vertical = 14.dp)) { listOf(Triple(fmt(h?.num("total")), "عرض شغال", Brand), Triple(if (all >= 10000) "${Math.round(all / 1000)}K" else if (all > 0) fmt(all) else "", "منتج", Ink), Triple(fmt(h?.num("drops_24h")), "سعر نزل", Ink)).forEach { (n, l, c) -> Column(Modifier.weight(1f).semantics(true) {}, horizontalAlignment = Alignment.CenterHorizontally) { Tx(n.ifEmpty { "—" }, 22.0, K, c); Tx(l, 12.0, c = Mute) } } } }
@Composable private fun Sec(t: String, sub: String?, more: String, f: () -> Unit) = Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 6.dp), verticalAlignment = Alignment.Bottom) { Column(Modifier.weight(1f)) { Tx(t, 19.0, K); if (sub != null) Tx(sub, 13.0, M, Mute) }; Row(Modifier.press("$more: $t", f = f).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) { Tx(more, 14.0, X, hex(0xd9480f)); Chev(hex(0xd9480f)) } }
@Composable private fun StoreGrid() = Column(Modifier.padding(horizontal = 16.dp), Arrangement.spacedBy(10.dp)) { app.stores.chunked(3).forEach { row -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { row.forEach { s ->
    Column(Modifier.weight(1f).press { if (s.on) app.openDeals { it.copy(store = s.id) } else app.say("متجر ${s.name} هيتضاف قريباً 🔜") }.alpha2(if (s.on) 1f else .5f).clip(RoundedCornerShape(20.dp)).background(storeBg(s.id)).padding(vertical = 13.dp), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) {
        Box(Modifier.padding(bottom = 4.dp).size(54.dp).clip(CircleShape).background(Color.White), Alignment.Center) { StoreLogo(s, 38) }; Tx(s.name, 14.0, K, storeFg(s.id), lines = 1); Tx(if (s.on) app.home?.obj("counts")?.num(s.id)?.let { fmt(it) + " عرض" } ?: "مباشر" else "قريباً", 12.0, c = storeFg(s.id).copy(alpha = .85f), lines = 1) } }; repeat(3 - row.size) { Spacer(Modifier.weight(1f)) } } } }

@Composable fun MarketScreen() { var sort by remember { mutableStateOf("pct") }; var store by remember { mutableStateOf("") }; val rows = remember(app.market, sort, store) { marketSort(app.market, sort, store) }
    LaunchedEffect(Unit) { if (app.market.isEmpty()) app.loadMarket() }; val n = cols()
    Column(Modifier.fillMaxSize().background(Bg)) { NavHead("عروض سوبر ماركت"); Refresh({ app.loadMarket() }) { LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(top = 8.dp, bottom = bar())) {
        item { Column(verticalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(bottom = 7.dp)) { Tx("الألبان والجبن والبيض، الزيوت والسمن، الرز، السكر، الدقيق، الشاي، المكرونة — من كل المتاجر", 13.0, M, Mute, Modifier.padding(horizontal = 16.dp)); SortMenu(sort, allSorts, Modifier.padding(horizontal = 16.dp)) { sort = it }; StoreChips(store, app.market.map { it.store }.toSet()) { store = it } } }
        if (app.market.isEmpty()) skeletons() else cards(rows, n) } } } }

// ═════ العروض والبحث
object Feed {
    var rows by mutableStateOf(listOf<Product>()); var loading by mutableStateOf(false); var done by mutableStateOf(false); var error by mutableStateOf(false); var autoAll by mutableStateOf(false); var last: Filter? = null
    private var shown = HashSet<String>(); private var offset = 0; private var token = 0
    private fun sorted(r: List<Product>, f: Filter) = if (f.sort == "cheap") r.sortedBy { it.price } else if (f.sort == "exp") r.sortedByDescending { it.price } else r
    suspend fun reset(f: Filter) { token++; last = f; offset = 0; shown = HashSet(); done = false; error = false; autoAll = false; rows = emptyList(); loading = false; next(f) }
    suspend fun reload(f: Filter) { val t = ++token; val pg = runCatching { API.page(f.copy(all = autoAll).path(0, app.minDiscount, app.liveStores.map { it.id })) }.getOrNull(); if (t != token) return; loading = false; if (pg == null) { app.say("حصلت مشكلة في الاتصال"); return }; val (r, n) = pg; shown = HashSet(); rows = sorted(cheapTop(r, shown, f::ok), f); offset = n; done = n < Filter.PAGE; error = false }
    suspend fun next(f: Filter) {
        if (loading || done) return; loading = true; error = false; val t = token; var got = 0
        while (!done && got < 6) {
            val pg = runCatching { API.page(f.copy(all = autoAll).path(offset, app.minDiscount, app.liveStores.map { it.id })) }.getOrNull(); if (t != token) return
            if (pg == null) { error = true; loading = false; return }; val (r, n) = pg
            if (offset == 0 && n < 6 && f.store.isNotEmpty() && !autoAll && f.q.isEmpty() && f.type.isEmpty()) { autoAll = true; continue }
            val v = sorted(cheapTop(r, shown, f::ok), f); rows = rows + v; got += v.size; offset += n; done = n < Filter.PAGE
        }
        loading = false
    }
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun FeedScreen() {
    val f = app.filter; var sheet by remember { mutableStateOf(false) }; val st = rememberLazyListState(); val n = cols()
    LaunchedEffect(f) { if (Feed.last != f || (Feed.rows.isEmpty() && !Feed.done)) { st.scrollToItem(0); Feed.reset(f) } }
    Refresh({ Feed.reload(app.filter) }) { LazyColumn(Modifier.fillMaxSize().background(Bg), st, PaddingValues(bottom = bar())) {
        item("top") { TopBar() }
        item("tools") { Column(Modifier.padding(top = 4.dp, bottom = 7.dp), Arrangement.spacedBy(12.dp)) {
            Title(f)
            Row(Modifier.padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) { SortMenu(f.sort, if (f.q.isEmpty()) allSorts else listOf("rel" to "الأقرب لبحثك") + allSorts, Modifier.weight(1f)) { app.filter = app.filter.copy(sort = it) }
                Row(Modifier.press { sheet = true }.box(12, line = Brand).padding(horizontal = 14.dp).height(44.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Ic(Icons.Rounded.Tune, 18, hex(0xd9480f)); Tx("فلترة", 14.0, X, hex(0xd9480f)); if (f.active > 0) Box(Modifier.defaultMinSize(20.dp, 20.dp).clip(CircleShape).background(hex(0xd9480f)), Alignment.Center) { Tx("${f.active}", 11.0, K, Color.White) } } }
            StoreChips(f.store) { app.filter = app.filter.copy(store = it, stores = emptyList()) }
            ChipRow { app.cats.forEach { c -> Chip(if (c.id.isEmpty()) "كل الأقسام" else c.name, f.cat == c.id, { Text(c.icon) }) { app.filter = app.filter.copy(cat = c.id) } } }
            if (Feed.autoAll && Feed.rows.isNotEmpty()) Box(Modifier.padding(horizontal = 16.dp).fillMaxWidth().box(12, hex(0xfff7e6), null).padding(12.dp)) { Tx("المتجر ده مفيهوش عروض كتير دلوقتي، فبنعرضلك كل منتجاته بأسعارها الحالية 👇", 13.0, c = hex(0x92400e)) }
        } }
        if (Feed.rows.isEmpty()) { if (Feed.error) item { Empty("📡", "حصلت مشكلة في الاتصال", "جرّب تاني") { main.launch { Feed.reset(app.filter) } } } else if (Feed.loading || !Feed.done) skeletons() else item { Empty("🤷‍♂️", if (f.q.isEmpty()) "مفيش عروض بالفلتر دا دلوقتي" else "مفيش منتج بالاسم دا — جرّب كلمة أقصر", "امسح الفلاتر") { app.openDeals() } } }
        else { cards(Feed.rows, n) { main.launch { Feed.next(app.filter) } }; item("end") { Box(Modifier.fillMaxWidth().heightIn(min = 60.dp), Alignment.Center) { if (Feed.error) Box(Modifier.press { main.launch { Feed.next(app.filter) } }.padding(12.dp)) { Tx("حصلت مشكلة — جرّب تاني", 14.0, X, hex(0xd9480f)) } else if (Feed.done) Tx("✅ ده كل اللي موجود", 13.0, c = Mute) else CircularProgressIndicator(Modifier.size(26.dp), Deep, 3.dp) } } }
    }; TopShade(st) }
    if (sheet) ModalBottomSheet({ sheet = false }, sheetState = rememberModalBottomSheetState(true), containerColor = Bg) { FilterSheet(f) { app.filter = it; sheet = false } }
}
@Composable private fun Title(f: Filter) { val sn = if (f.store.isEmpty()) "" else app.store(f.store).name; val cn = allCats.firstOrNull { it.id == f.cat && f.cat.isNotEmpty() }?.name ?: ""
    val (a, b, c) = when { f.q.isNotEmpty() -> Triple("نتايج «", f.q, "»"); f.type == "drop" -> Triple("📉 ", "نزل سعره", " دلوقتي"); f.type == "lowest" -> Triple("⭐ ", "أقل سعر تاريخي", ""); sn.isNotEmpty() -> Triple("عروض ", sn, ""); cn.isNotEmpty() -> Triple("عروض ", cn, ""); else -> Triple("أحدث ", "العروض", "") }
    val n = if (f.store.isEmpty()) app.home?.num("total") else app.home?.obj("counts")?.num(f.store); val all = if (f.store.isEmpty()) app.home?.num("all_total") else app.home?.obj("all_counts")?.num(f.store)
    Column(Modifier.padding(horizontal = 16.dp)) { Text(androidx.compose.ui.text.buildAnnotatedString { append(a); pushStyle(androidx.compose.ui.text.SpanStyle(Deep)); append(b); pop(); append(c) }, style = ty(21.0, K)); Tx((all?.let { fmt(it) + " منتج بنتابعه · " } ?: "") + (n?.let { fmt(it) + " منهم عليه عرض" } ?: "بيتحدث لحظياً ⚡"), 13.0, M, Mute) } }
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun FilterSheet(f0: Filter, apply: (Filter) -> Unit) { var d by remember { mutableStateOf(f0) }
    @Composable fun H(t: String) = Tx(t, 15.0, K, m = Modifier.padding(top = 8.dp))
    @Composable fun Fl(c: @Composable FlowRowScope.() -> Unit) = FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = c)
    Column { Column(Modifier.weight(1f, false).verticalScroll(rememberScrollState()).padding(horizontal = 18.dp), Arrangement.spacedBy(10.dp)) {
        if (d.store.isEmpty()) { H("المتاجر (اختار متجر أو أكتر)"); Fl { app.liveStores.forEach { s -> Chip(s.name, s.id in d.stores, { StoreLogo(s, 20) }) { d = d.copy(stores = if (s.id in d.stores) d.stores - s.id else d.stores + s.id) } } } }
        H("القسم"); Fl { app.cats.forEach { c -> Chip(c.name, d.cat == c.id, { Text(c.icon) }) { d = d.copy(cat = c.id) } } }
        H("نسبة الخصم"); Fl { allPcts.forEach { (v, t) -> Chip(t, d.pct == v) { d = d.copy(pct = v) } } }
        H("اتحدث في"); Fl { allSince.forEach { (v, t) -> Chip(t, d.since == v) { d = d.copy(since = v) } } } }
        Row(Modifier.fillMaxWidth().padding(top = 12.dp).background(Color.White).navigationBarsPadding().padding(horizontal = 18.dp, vertical = 10.dp), Arrangement.spacedBy(10.dp)) { if (d.active > 0) Box(Modifier.press { d = d.copy(cat = "", pct = 0, since = 0, stores = emptyList()) }.box(14, Bg, null).padding(horizontal = 20.dp).height(54.dp), Alignment.Center) { Tx("امسح", 15.0, X) }; BigButton("عرض النتايج", m = Modifier.weight(1f)) { apply(d) } } }
}

// ═════ الأقسام والمتاجر
@Composable private fun Page(b: String, sub: String, refresh: suspend () -> Unit, c: LazyListScope.() -> Unit) = Refresh(refresh) { HeadBg(Modifier.fillMaxWidth().height(230.dp)); LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), rememberLazyListState(), PaddingValues(16.dp, 16.dp, 16.dp, bar()), verticalArrangement = Arrangement.spacedBy(14.dp)) { item { Head(b, sub) }; c() } }
@Composable fun CatsScreen() = Box(Modifier.fillMaxSize().background(Bg)) { Page("الأقسام", "اختار القسم اللي يهمك", { app.refresh() }) { items(app.cats.drop(1).chunked(3)) { r -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { r.forEach { c -> Column(Modifier.weight(1f).press { app.openDeals { it.copy(cat = c.id) } }.box().padding(vertical = 14.dp, horizontal = 6.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) { Text(c.icon, fontSize = 34.sp); Fit(c.name, 13.5, X, m = Modifier.fillMaxWidth(), lines = 2, min = 2, center = true) } }; repeat(3 - r.size) { Spacer(Modifier.weight(1f)) } } } } }
@Composable fun StoresScreen() = Box(Modifier.fillMaxSize().background(Bg)) { Page("المتاجر", "كل متجر وآخر مرة اتأكدنا من أسعاره", { app.refresh() }) { items(app.stores, { it.id }) { s -> val c = storeFg(s.id)
    Row(Modifier.fillMaxWidth().press { if (s.on) app.openDeals { it.copy(store = s.id) } }.clip(RoundedCornerShape(20.dp)).background(storeBg(s.id)).padding(14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Box(Modifier.size(54.dp).clip(CircleShape).background(Color.White), Alignment.Center) { StoreLogo(s, 38) }
        Column(Modifier.weight(1f)) { Tx(s.name, 17.0, K, c); Tx(if (s.on) "${fmt(app.home?.obj("counts")?.num(s.id))} عرض من ${fmt(app.home?.obj("all_counts")?.num(s.id))} منتج" else "قريباً", 13.0, c = c); app.checked[s.id]?.let { Tx("✓ اتأكدنا من الأسعار ${ago(it)}", 12.0, M, c) } }; Chev(c.copy(alpha = .6f), 22) } } } }

// ═════ صفحة المنتج
private val seenItems = HashMap<String, Product>()
@Composable fun ItemScreen(id: String, p0: Product?) {
    var p by remember(id) { mutableStateOf(p0 ?: seenItems[id]) }; var full by remember(id) { mutableStateOf(false) }; var missing by remember(id) { mutableStateOf(false) }; var hist by remember(id) { mutableStateOf(listOf<Pair<Long, Double>>()) }; var group by remember(id) { mutableStateOf(listOf<Product>()) }; var similar by remember(id) { mutableStateOf(listOf<Product>()) }; var live by remember(id) { mutableStateOf<Pair<String, Boolean>?>(null) }
    LaunchedEffect(id) { coroutineScope {
        val a = async { runCatching { API.product(id) } }; val h = async { runCatching { API.history(id) }.getOrDefault(emptyList()) }; val g = async { runCatching { API.compare(id) }.getOrDefault(emptyList()) }
        a.await().onSuccess { r -> if (r != null) { p = r; full = true; seenItems[id] = r } else missing = p == null }.onFailure { if (p == null) missing = true }
        hist = h.await(); val gg = g.await().filter { it.price > 0 }; if (gg.size > 1 && gg.any { it.store != p?.store }) group = gg.sortedWith(compareBy({ !app.available(it) }, { it.price }))
        val q = p ?: return@coroutineScope
        launch { q.category?.takeIf { it.isNotEmpty() }?.let { c -> runCatching { API.feed("deals_feed?select=${API.COLS}&category=eq.$c&discount_pct=gte.15&order=score.desc.nullslast&limit=12&store=in.(${app.liveStores.joinToString(",") { it.id }})") }.onSuccess { r -> similar = cheapTop(r, ok = okDisc).filter { it.id != id } } } }
        if (q.store == "breadfast") { val n = app.store(q.store).name; live = "⏳ بنتأكد من السعر دلوقتي على $n…" to true; val r = API.live(id); val pr = r?.num("price")
            live = if (r == null || !r.optBoolean("ok")) app.checked[q.store]?.let { "✅ السعر متأكد منه على $n ${ago(it)}" to true } else if (!r.optBoolean("found") || !r.optBoolean("in_stock") || pr == null) "⚠️ المنتج ده مش متوفر دلوقتي على $n" to false
                else if (Math.abs(pr - q.price) < 0.01 && (r.num("list") != null) == ((q.listPrice ?: 0.0) > q.price)) "✅ اتأكدنا من السعر دلوقتي على $n" to true else { p = q.copy(price = pr, listPrice = r.num("list")); ("⚠️ السعر اتغير على $n: بقى ${fmt(pr)} ج" + if (r.num("list") == null) " (العرض خلص)" else "") to false } }
    } }
    Column(Modifier.fillMaxSize().background(Bg)) {
        NavHead("") { p?.let { x -> Box(Modifier.press("مشاركة") { share(x) }.size(44.dp).clip(CircleShape).background(Color.White).border(1.dp, Hair, CircleShape), Alignment.Center) { Ic(Icons.Outlined.Share, 20, Deep) } } }
        val x = p
        Box(Modifier.weight(1f)) { if (x == null) { if (missing) Empty("🤷‍♂️", "المنتج مش موجود أو اتشال", "شوف العروض") { app.openDeals() } else Skeleton(520, Modifier.padding(16.dp)) }
            else Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 20.dp)) { Body(x, full, hist, group, live); if (similar.isNotEmpty()) { Tx("عروض شبهه", 19.0, K, m = Modifier.padding(start = 16.dp, end = 16.dp, top = 22.dp, bottom = 10.dp)); Rail(similar) } } }
        if (x != null) Box(Modifier.fillMaxWidth().background(Color.White).navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp)) { Row(Modifier.fillMaxWidth().press(on = x.url != null) { x.url?.let(::openUrl) }.clip(RoundedCornerShape(16.dp)).background(Deep).height(52.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { if (full) Ic(Icons.Rounded.ShoppingCart, 20, Color.White) else CircularProgressIndicator(Modifier.size(18.dp), Color.White, 2.dp); Tx("اشتري من ${app.store(x.store).name}", 16.0, K, Color.White); Tx("${fmt(x.price)} ج", 14.0, c = Color.White) } }
    }
}
@Composable private fun Body(p: Product, full: Boolean, hist: List<Pair<Long, Double>>, group: List<Product>, live: Pair<String, Boolean>?) = Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp).fillMaxWidth().box(20, line = null).padding(14.dp), Arrangement.spacedBy(12.dp)) {
    val lp = p.listPrice ?: 0.0; val pic = if (p.store != "hyperone") group.firstOrNull { it.store == "hyperone" && it.image != null }?.image ?: app.picture(p, group) else app.picture(p, group)
    Box(Modifier.fillMaxWidth().height(300.dp).box(18, line = hex(0xf0f1f4))) { Pic(pic, Modifier.fillMaxSize().padding(16.dp), 1000, size = 80); if (p.pct > 0) Box(Modifier.align(Alignment.TopStart).padding(12.dp).clip(CircleShape).background(Dark).padding(horizontal = 12.dp, vertical = 2.dp)) { Tx("\u200E-${p.pct}%", 15.0, K, Color.White) } }
    StoreTag(p.store, 13.0); SelectionContainer { Tx(p.title, 18.0, X) }
    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) { Row(verticalAlignment = Alignment.Bottom) { Tx(fmt(p.price), 32.0, K); Tx(" ج.م", 14.0, c = Mute, m = Modifier.padding(bottom = 8.dp)) }; if (lp > p.price) { Tx(fmt(lp), 16.0, c = hex(0x8a93a3), strike = true, m = Modifier.padding(bottom = 6.dp)); Box(Modifier.padding(bottom = 8.dp).clip(CircleShape).background(hex(0xffe066)).padding(horizontal = 10.dp, vertical = 1.dp)) { Tx("وفّر ${fmt(lp - p.price)} ج", 13.0, X, hex(0x3d2f00)) } } }
    unitPrice(p.title, p.price)?.let { Tx(it, 14.0, c = Mute) }
    live?.let { (t, ok) -> Box(Modifier.fillMaxWidth().box(12, if (ok) hex(0xecfdf5) else hex(0xfef2f2), null).padding(12.dp)) { Tx(t, 14.0, c = if (ok) hex(0x15803d) else hex(0xb91c1c)) } }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { val on = app.isFav(p.id); val n = app.list.firstOrNull { l -> l.id == p.id || app.offers[l.id]?.any { it.id == p.id } == true }?.qty ?: 0
        @Composable fun A(t: String, i: androidx.compose.ui.graphics.vector.ImageVector, o: Boolean, f: () -> Unit) = Row(Modifier.weight(1f).press(f = f).box(13, if (o) Mint else Peach, null).height(46.dp).padding(horizontal = 6.dp), Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Ic(i, 18, if (o) Green else Rust); Fit(t, 13.5, X, if (o) Green else Rust, Modifier.weight(1f, false)) }
        A(if (on) "في منتجاتي" else "ضيف لمنتجاتي", if (on) Icons.Rounded.Check else Icons.Rounded.Add, on) { app.toggleFav(p) }; if (app.feature("list")) A(if (n > 0) "في القايمة ($n)" else "قايمة المشتريات", if (n > 0) Icons.Rounded.ShoppingCart else Icons.Rounded.AddShoppingCart, n > 0) { app.addToList(p) } }
    if (group.isNotEmpty() && app.feature("compare")) { val av = group.filter(app::available); val mn = av.firstOrNull()?.price ?: 0.0
        Column(Modifier.fillMaxWidth().box(14, line = hex(0xeceef2))) { Tx("نفس المنتج في ${if (group.size == 2) "متجرين" else "${group.size} متاجر"}", 13.0, X, m = Modifier.fillMaxWidth().background(hex(0xfafbfc)).padding(horizontal = 12.dp, vertical = 8.dp))
            group.forEach { x -> Rule(); Row(Modifier.fillMaxWidth().then(if (x.id == p.id) Modifier.background(hex(0xfff7f2)) else Modifier.press { app.go(Route.Item(x.id, x)) }).padding(horizontal = 12.dp).heightIn(min = 46.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { StoreTag(x.store); Spacer(Modifier.weight(1f))
                if (app.available(x)) { if (av.size > 1) { if (x.price <= mn + 0.009) Box(Modifier.clip(CircleShape).background(Green).padding(horizontal = 8.dp)) { Tx("الأرخص", 11.0, X, Color.White) } else Tx("+${fmt(x.price - mn)} ج", 11.0, c = Red) }; Tx("${fmt(x.price)} ج", 15.0, K) } else Tx("غير متوفر", 13.0, X, Mute)
                Box(Modifier.widthIn(min = 52.dp), Alignment.CenterEnd) { Tx(if (x.id == p.id) "إنت هنا" else ago(maxOf(app.checked[x.store] ?: 0L, parseDate(x.lastSeen) ?: 0L)), 11.0, M, Mute) } } }
            if (group.any { it.store == "talabat" }) Tx("أسعار طلبات ممكن تختلف شوية حسب منطقتك", 11.0, M, Mute, Modifier.fillMaxWidth().background(hex(0xfafbfc)).padding(horizontal = 12.dp, vertical = 6.dp)) } }
    val low = p.lowPrice ?: 0.0; val hi = p.highPrice ?: 0.0
    val (t, bg, fg) = when { !full -> Triple("… بنحلل السعر", 0xf1f3f7, 0x374151); p.fake -> Triple("⚠️ الخصم دا مشكوك فيه — السعر كان أقل من كدا قبل كدا.", 0xfff4d6, 0x8a4b00); hist.size < 2 -> Triple("🆕 لسه بادئين نتابع سعر المنتج دا — هنقولك أول ما يتغير.", 0xf1f3f7, 0x374151); low > 0 && p.price <= low && hi > p.price -> Triple("✅ دا أقل سعر سجلناه للمنتج — لقطة حقيقية.", 0xe7f6ee, 0x0b7a43); low > 0 && p.price <= low * 1.05 -> Triple("✅ السعر قريب جداً من أقل سعر سجلناه.", 0xe7f6ee, 0x0b7a43); else -> Triple("ℹ️ سعر عادي — ممكن يستاهل تستنى نزول.", 0xf1f3f7, 0x374151) }
    Box(Modifier.fillMaxWidth().box(14, hex(bg), null).padding(horizontal = 14.dp, vertical = 10.dp)) { Tx(t, 14.0, X, hex(fg)) }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf("أقل سعر" to fmt(p.lowPrice), "أعلى سعر" to fmt(p.highPrice), "قوة اللقطة" to fmt(p.score ?: 0.0)).forEach { (k, v) -> Column(Modifier.weight(1f).box(12, Bg, null).padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) { Tx(k, 11.5, M, Mute); Tx(v.ifEmpty { "—" }, 15.0, K) } } }
    Tx("📈 تاريخ السعر", 15.0, K, m = Modifier.padding(top = 4.dp)); if (hist.size < 2) Box(Modifier.fillMaxWidth().box(14, Bg, null).heightIn(min = 70.dp), Alignment.Center) { Tx("لسه بنجمع تاريخ السعر للمنتج دا", 13.0, c = Mute) } else Chart(hist)
    if (full) Tx(listOfNotNull(p.lastChange?.let { "آخر تغيير في السعر " + ago(parseDate(it)) }, p.firstSeen?.let { "بنتابعه " + ago(parseDate(it)) }).joinToString(" · "), 12.0, M, Mute)
}
@Composable private fun Chart(h: List<Pair<Long, Double>>) { val tm = rememberTextMeasurer(); val st = ty(11.0, c = Mute); val ys = h.map { it.second }; val lo = ys.min() * 0.97; val hi = maxOf(ys.max() * 1.03, lo + 1)
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { Canvas(Modifier.fillMaxWidth().box(14, Bg, null).padding(12.dp).height(190.dp).semantics { contentDescription = "رسم تاريخ السعر، من ${fmt(ys.min())} إلى ${fmt(ys.max())} جنيه" }) {
        val l = 40.dp.toPx(); val b = 22.dp.toPx(); val w = size.width - l; val hh = size.height - b; val t0 = h.first().first; val t1 = maxOf(System.currentTimeMillis(), t0 + 1); val pts = h + (t1 to ys.last()); fun X(t: Long) = l + w * ((t - t0).toFloat() / (t1 - t0))
        fun Y(v: Double) = (hh * (1 - (v - lo) / (hi - lo))).toFloat()
        for (i in 0..3) { val v = lo + (hi - lo) * i / 3; drawLine(hex(0xe3e6ec), Offset(l, Y(v)), Offset(size.width, Y(v)), 1.dp.toPx()); drawText(tm, fmt(v), Offset(0f, (Y(v) - 9.dp.toPx()).coerceIn(0f, hh - 14.dp.toPx())), st) }
        val path = Path().apply { moveTo(X(pts[0].first), Y(pts[0].second)); for (i in 1 until pts.size) { lineTo(X(pts[i].first), Y(pts[i - 1].second)); lineTo(X(pts[i].first), Y(pts[i].second)) } }
        drawPath(Path().apply { addPath(path); lineTo(size.width, hh); lineTo(l, hh); close() }, Brush.verticalGradient(listOf(Brand.copy(alpha = .2f), Brand.copy(alpha = 0f)), 0f, hh)); drawPath(path, Brand, style = Stroke(2.5.dp.toPx()))
        val f = SimpleDateFormat("dd/MM", Locale.ENGLISH); for (i in 0..3) { val t = t0 + (t1 - t0) * i / 3; val m = tm.measure(f.format(Date(t)), st); drawText(m, topLeft = Offset((X(t) - m.size.width / 2).coerceIn(l, size.width - m.size.width), hh + 4.dp.toPx())) } } } }

// ═════ منتجاتي
@Composable fun MineScreen() {
    LaunchedEffect(Unit) { app.loadFam() }; if (app.showList && app.feature("list")) LaunchedEffect(Unit) { app.loadOffers() }
    var add by remember { mutableStateOf(false) }; var open by remember { mutableStateOf<String?>(null) }; val list = app.showList && app.feature("list"); val dropped = app.favs.filter { f -> app.best(f)?.let { (app.bases[f.id] ?: f.price) - it.price > 0.005 } == true }
    if (!list && app.mine == "notes") DisposableEffect(Unit) { onDispose { app.readNotes() } }
    Box(Modifier.fillMaxSize().background(Bg)) { Page("منتجاتي", if (list) "طلبات البيت وإجماليها في كل متجر" else "بنتابع أسعارها ونبلغك بأي نزول", { if (list) app.loadOffers(full = true) else { app.loadFam(full = true); Watcher.check(); app.loadNotes() } }) {
        if (app.feature("list")) item { Row(Modifier.fillMaxWidth().box(15, line = hex(0xe3e6ec)).padding(4.dp), Arrangement.spacedBy(4.dp)) { listOf(Triple("بتابعها", Icons.Rounded.Notifications, false), Triple("قايمة المشتريات", Icons.Rounded.ShoppingCart, true)).forEach { (t, i, v) -> val on = list == v; Row(Modifier.weight(1f).press { app.showList = v }.clip(RoundedCornerShape(11.dp)).background(if (on) Deep else Color.Transparent).height(44.dp).padding(horizontal = 6.dp), Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Ic(i, 18, if (on) Color.White else Ink); Fit(t, 14.0, K, if (on) Color.White else Ink, Modifier.weight(1f, false)) } } } }
        if (list) shopList(open, { open = if (open == it) null else it }) { add = true }
        else {
            item { Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(7.dp)) { listOf(Triple("items", "منتجاتي", app.favs.size), Triple("drops", "نزل سعرها", dropped.size), Triple("notes", "الإشعارات", app.unread)).forEach { (k, t, n) -> Chip(if (n > 0) "$t $n" else t, app.mine == k) { app.mine = k } } } }
            when (app.mine) {
                "items" -> if (app.favs.isEmpty()) item { Empty("🔔", "لسه مضفتش منتجات.\nدوس «ضيف لمنتجاتي» تحت أي منتج،\nوهنبلغك أول ما سعره ينزل.", "شوف العروض") { app.openDeals() } } else { item { AlertsRow() }; items(app.favs, { it.id }) { FavRow(it) } }
                "drops" -> if (dropped.isEmpty()) item { Empty("📉", if (app.favs.isEmpty()) "ضيف منتجات الأول،\nواللي سعره ينزل هتلاقيه هنا." else "مفيش منتج سعره نزل من ساعة ما ضفته.\nأول ما ينزل هتلاقيه هنا.") } else items(dropped, { it.id }) { FavRow(it) }
                else -> { item { AlertsRow() }; if (app.notes.isEmpty()) item { Empty("🔔", "لسه مفيش إشعارات.\nهيوصلك إشعار لما منتج سعره ينزل،\nأو يرجع متوفر، أو يبقى أرخص في متجر تاني.") }
                    items(app.notes, { it.id }) { n -> Row(Modifier.fillMaxWidth().press { app.go(Route.Item(n.open, null)) }.box().padding(12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Pic(n.image, Modifier.size(60.dp)); Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Tx(n.head, 14.0, K, if (n.kind == "back") hex(0x1f4fa8) else Green); Tx(n.title, 12.5, lines = 1); Tx("${n.sub} · ${ago(n.at)}", 12.0, M, Mute) }; if (!n.read) Box(Modifier.size(9.dp).clip(CircleShape).background(Deep)) } }
                    if (app.notes.isNotEmpty()) item { Box(Modifier.fillMaxWidth().press { app.clearNotes() }.heightIn(min = 44.dp), Alignment.Center) { Tx("امسح السجل", 14.0, X, Mute) } } }
            }
        } }
        if (add) AddSheet { add = false } }
}
@Composable private fun AlertsRow() { val ok = remember(app.tick) { Notifier.allowed() }
    if (ok) Row(Modifier.fillMaxWidth().box(14, Mint, null).padding(12.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Ic(Icons.Rounded.NotificationsActive, 22, Green); Column { Tx("هيوصلك إشعار للمنتجات اللي جرسها شغال 🔔", 13.0, X); Disk.raw("marks_at")?.toLongOrNull()?.let { Tx("آخر فحص ${ago(it)}", 12.0, M, Mute) } } }
    else Row(Modifier.fillMaxWidth().press { ctx.startActivity(android.content.Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, ctx.packageName).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }.box(14, Deep, null).padding(horizontal = 14.dp).heightIn(min = 50.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Ic(Icons.Rounded.Notifications, 20, Color.White); Tx("شغّل إشعارات منتجاتك", 14.0, K, Color.White, Modifier.weight(1f)); Chev(Color.White) } }
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun FavRow(f: Product) { val on = f.id !in app.muted; val g = app.fam[f.id] ?: emptyList(); val b = app.best(f); val cur = b ?: g.firstOrNull { it.id == f.id } ?: f
    Column(Modifier.fillMaxWidth().box().padding(12.dp), Arrangement.spacedBy(10.dp)) { Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.weight(1f).press { app.go(Route.Item(cur.id, cur)) }, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Pic(app.picture(f, g), Modifier.size(84.dp)); Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { Tx(f.title, 13.0, lines = 2); Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { Tx("${money(cur.price)} ج", 18.0, K, lines = 1); if (g.isNotEmpty()) { if (b == null) Tx("غير متوفر", 12.0, X, Mute) else { val d = b.price - (app.bases[f.id] ?: f.price); if (Math.abs(d) < 0.005) Tx("نفس السعر", 12.0, c = Mute) else Tx(if (d < 0) "↓ نزل ${money(-d)} ج" else "↑ زاد ${money(d)} ج", 12.0, X, if (d < 0) Green else Red, lines = 1) } } }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) { StoreTag(cur.store); if (b != null && g.count(::stocked) > 1) Tx("الأرخص", 11.0, X, Green, lines = 1) } } }
        Column(Modifier.width(54.dp), horizontalAlignment = Alignment.CenterHorizontally) { Column(Modifier.press(if (on) "وقّف إشعارات المنتج" else "شغّل إشعارات المنتج") { app.toggleAlert(f.id) }, horizontalAlignment = Alignment.CenterHorizontally) { Box(Modifier.size(44.dp).clip(CircleShape).background(if (on) Peach else Bg), Alignment.Center) { Ic(if (on) Icons.Rounded.Notifications else Icons.Rounded.NotificationsOff, 22, if (on) hex(0xd9480f) else Mute) }; Tx(if (on) "شغال" else "مقفول", 11.0, X, if (on) hex(0xd9480f) else Mute) }; Box(Modifier.press("شيل من منتجاتي") { app.toggleFav(f) }.size(52.dp, 36.dp), Alignment.Center) { Tx("شيل", 12.0, X, Red) } } }
        if (g.size > 1) FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { g.sortedWith(compareBy({ !stocked(it) }, { it.price }, { it.store })).forEach { x -> val ok = stocked(x); val low = ok && x.price <= (b?.price ?: 0.0) + 0.005; Row(Modifier.press("${app.store(x.store).name} ${if (ok) money(x.price) + " جنيه" else "غير متوفر"}") { app.go(Route.Item(x.id, x)) }.box(11, if (low) Mint else Bg, null).padding(horizontal = 10.dp).height(40.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) { StoreLogo(app.store(x.store), 20); Tx(if (ok) "${money(x.price)} ج" else "خلصان", 12.5, if (low) K else B, if (low) Green else if (ok) Ink else Mute, lines = 1) } } } } }

// ═════ قايمة المشتريات
data class StoreSum(val id: String, val total: Double, val have: Map<String, Product>, val missing: List<ListItem>)
class Sums(val sums: List<StoreSum>, val split: Double, val splitStores: Set<String>, val none: List<ListItem>)
fun shopSums(list: List<ListItem>, offers: Map<String, List<Product>>, stores: List<String>): Sums {
    val t = HashMap<String, Double>(); val h = HashMap<String, HashMap<String, Product>>(); val ms = HashMap<String, ArrayList<ListItem>>(); var split = 0.0; val used = HashSet<String>(); val none = ArrayList<ListItem>()
    for (i in list.filter { !it.done }) { val best = HashMap<String, Product>(); (offers[i.id] ?: listOf(i.p)).filter { it.store in stores && stocked(it) }.forEach { x -> if (best[x.store]?.let { x.price < it.price } != false) best[x.store] = x }
        val m = best.values.minWithOrNull(compareBy({ it.price }, { it.store })); if (m == null) { none.add(i); continue }; split += m.price * i.qty; used.add(m.store)
        for (s in stores) { val x = best[s]; if (x != null) { t[s] = (t[s] ?: 0.0) + x.price * i.qty; h.getOrPut(s) { HashMap() }[i.id] = x } else ms.getOrPut(s) { ArrayList() }.add(i) } }
    return Sums(stores.filter { h[it] != null }.map { StoreSum(it, t[it]!!, h[it]!!, ms[it] ?: emptyList()) }.sortedWith(compareBy({ it.missing.size }, { it.total }, { it.id })), split, used, none)
}
@OptIn(ExperimentalLayoutApi::class)
private fun LazyListScope.shopList(open: String?, toggle: (String) -> Unit, add: () -> Unit) {
    val r = shopSums(app.list, app.offers, app.liveStores.map { it.id })
    item { BigButton("ضيف طلبات للقايمة", icon = Icons.Rounded.Search, f = add) }
    if (app.list.isEmpty()) { item { Empty("🛒", "اكتب طلبات البيت،\nونقولك القايمة كلها بكام في كل متجر\nوإيه الناقص عنده.") }; return }
    if (r.sums.isNotEmpty()) { item { Tx("القايمة بكام في كل متجر؟", 17.0, K) }
        item { Column(Modifier.fillMaxWidth().box()) { r.sums.forEachIndexed { i, s -> val full = s.missing.isEmpty() && r.none.isEmpty(); if (i > 0) Rule()
            Row(Modifier.fillMaxWidth().press { toggle(s.id) }.padding(horizontal = 14.dp).heightIn(min = 62.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { StoreLogo(app.store(s.id), 34); Column(Modifier.weight(1f)) { FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) { Tx(app.store(s.id).name, 15.0, K, lines = 1); if (i == 0 && full) Box(Modifier.clip(CircleShape).background(Green).padding(horizontal = 8.dp)) { Tx("الأرخص", 11.0, X, Color.White, lines = 1) } }; Tx(if (s.missing.isEmpty()) "✓ كل الطلبات عنده" else "عنده ${s.have.size} من ${s.have.size + s.missing.size}", 12.0, X, if (s.missing.isEmpty()) Green else hex(0xb45309)) }; Tx("${money(s.total)} ج", 18.0, K, lines = 1); Ic(Icons.Outlined.KeyboardArrowDown, 18, Mute, Modifier.rotate(if (open == s.id) 180f else 0f)) }
            if (open == s.id) Column(Modifier.fillMaxWidth().background(hex(0xfafbfc)).padding(horizontal = 14.dp, vertical = 6.dp)) { app.list.filter { !it.done }.forEach { l -> val x = s.have[l.id]; if (x != null) Row(Modifier.fillMaxWidth().press { app.go(Route.Item(x.id, x)) }.heightIn(min = 44.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Tx(if (l.qty > 1) "${l.qty} × ${l.p.title}" else l.p.title, 12.5, lines = 1, m = Modifier.weight(1f)); Tx("${money(x.price * l.qty)} ج", 13.0, K); Chev(Mute, 14) } }; s.missing.forEach { l -> Row(Modifier.fillMaxWidth().heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically) { Tx(l.p.title, 12.5, c = Mute, lines = 1, m = Modifier.weight(1f)); Tx("ناقص", 12.0, X, hex(0xb45309)) } } } } } }
        if (r.splitStores.size > 1) item { val full = r.sums.firstOrNull { it.missing.isEmpty() }; Column(Modifier.fillMaxWidth().box(14, Mint, null).padding(12.dp), Arrangement.spacedBy(2.dp)) { Tx("لو جبت كل حاجة من أرخص متجر ليها: ${money(r.split)} ج", 14.0, K, Green); Tx("هتطلب من ${if (r.splitStores.size == 2) "متجرين" else "${r.splitStores.size} متاجر"}: ${r.splitStores.map { app.store(it).name }.sorted().joinToString("، ")}" + (full?.let { if (it.total - r.split > 0.5) " · أوفر بـ ${money(it.total - r.split)} ج من ${app.store(it.id).name}" else "" } ?: ""), 12.5, M, hex(0x374151)) } }
        item { Tx("الإجمالي من غير مصاريف التوصيل. «ناقص» معناه إننا مش لاقيين نفس المنتج عند المتجر، وممكن يكون عنده بديل.", 12.0, M, Mute) } }
    if (r.none.isNotEmpty()) item { Box(Modifier.fillMaxWidth().box(12, hex(0xfff7e6), null).padding(12.dp)) { Tx("مش متوفر دلوقتي في أي متجر: ${r.none.joinToString("، ") { it.p.title }}", 12.5, c = hex(0x92400e)) } }
    item { Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { Tx("القايمة", 17.0, K, m = Modifier.weight(1f)); if (app.list.any { it.done }) Box(Modifier.press { app.list = app.list.filter { !it.done }; app.saveList() }.heightIn(min = 44.dp), Alignment.Center) { Tx("شيل اللي اتشترى", 13.0, X, Red) } } }
    item { Column(Modifier.fillMaxWidth().box()) { app.list.forEachIndexed { k, i -> if (k > 0) Rule(); val live = app.liveStores.map { it.id }; val st = (app.offers[i.id] ?: listOf(i.p)).filter { it.store in live && stocked(it) }.map { it.store }.toSet()
        Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 8.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Box(Modifier.press(if (i.done) "رجّعه للقايمة" else "اتشترى") { app.toggleDone(i.id) }.size(40.dp, 44.dp), Alignment.Center) { Ic(if (i.done) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, 26, if (i.done) Green else hex(0xb6bcc8)) }
            Row(Modifier.weight(1f).press { app.go(Route.Item(i.id, i.p)) }.alpha2(if (i.done) .5f else 1f), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Pic(app.picture(i.p, app.offers[i.id]), Modifier.size(50.dp), size = 24); Column { Tx(i.p.title, 13.0, lines = 2, strike = i.done); Tx(if (st.isEmpty()) "غير متوفر دلوقتي" else if (st.size == 1) "في ${app.store(st.first()).name} بس" else if (st.size == 2) "في متجرين" else "في ${st.size} متاجر", 11.5, M, Mute, lines = 1) } }
            Row(Modifier.clip(CircleShape).background(Bg), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.press(if (i.qty > 1) "قلل الكمية" else "شيل من القايمة") { app.setQty(i.id, i.qty - 1) }.size(38.dp, 44.dp), Alignment.Center) { Ic(if (i.qty > 1) Icons.Rounded.Remove else Icons.Outlined.Delete, 18, if (i.qty > 1) Ink else Red) }; Tx("${i.qty}", 14.0, K); Box(Modifier.press("زود الكمية") { app.setQty(i.id, i.qty + 1) }.size(38.dp, 44.dp), Alignment.Center) { Ic(Icons.Rounded.Add, 18) } } } } } }
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun AddSheet(close: () -> Unit) { var q by remember { mutableStateOf("") }; var rows by remember { mutableStateOf(listOf<Product>()) }; var st by remember { mutableIntStateOf(0) }; var again by remember { mutableIntStateOf(0) }
    LaunchedEffect(q, again) { delay(350); val s = q.trim(); if (s.length < 2) { rows = emptyList(); st = 0; return@LaunchedEffect }; st = 1
        val live = app.liveStores.map { it.id }.toSet(); val r = try { API.feed("search?q=${API.enc(s)}&sort=rel&limit=40&offset=0").filter { it.store in live && it.price >= 1 }.distinctBy { it.id } } catch (e: java.io.IOException) { st = 3; rows = emptyList(); return@LaunchedEffect }
        app.cmpReady(6000); val two = r.filter { it.id in app.cmp }; two.take(24).chunked(8).forEach { c -> coroutineScope { c.forEach { p -> launch { app.loadGroup(p.id) } } } }
        val had = HashSet<String>(); rows = (two + r.filter { it.id !in app.cmp }).filter { p -> if (p.id in had) false else { had.add(p.id); app.groups[p.id]?.forEach { had.add(it.id) }; true } }; st = 2 }
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(true), containerColor = Bg) { Column(Modifier.fillMaxHeight(0.92f)) {
        Row(Modifier.padding(horizontal = 16.dp).padding(bottom = 12.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Box(Modifier.weight(1f)) { SearchBox("لبن، رز، زيت…", q, { q = it }, 16.0) }; Box(Modifier.press(f = close).size(44.dp), Alignment.Center) { Tx("تم", 16.0, K, hex(0xd9480f)) } }
        LazyColumn(Modifier.weight(1f).imePadding(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (st == 3) item { Empty("📡", "حصلت مشكلة في الاتصال", "جرّب تاني") { again++ } } else if (st == 2 && rows.isEmpty()) item { Empty("🤷‍♂️", "مفيش منتج بالاسم دا — جرّب كلمة أقصر") } else if (st == 1 && rows.isEmpty()) item { Box(Modifier.fillMaxWidth().padding(40.dp), Alignment.Center) { CircularProgressIndicator(color = Deep) } }
            items(rows, { it.id }) { p -> val g = (app.groups[p.id] ?: emptyList()).filter(app::available); val b = g.minByOrNull { it.price } ?: p; val k = g.map { it.store }.toSet().size; val n = app.list.firstOrNull { i -> i.id == p.id || app.groups[p.id]?.any { it.id == i.id } == true }?.qty ?: 0
                Row(Modifier.fillMaxWidth().press { app.addToList(p) }.semantics(true) { stateDescription = if (n > 0) "في القايمة $n" else "" }.box(16, line = null).padding(10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Pic(app.picture(p), Modifier.size(56.dp), size = 26); Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Tx(p.title, 13.0, lines = 2); Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) { Tx("${money(b.price)} ج", 14.0, K, lines = 1); Tx(app.store(b.store).name, 11.5, X, Mute, lines = 1); if (k > 1) Tx(if (k == 2) "الأرخص من متجرين" else "الأرخص من $k متاجر", 11.5, X, Green, lines = 1) } }
                    Box(Modifier.size(36.dp).clip(CircleShape).background(if (n > 0) Green else Peach), Alignment.Center) { if (n > 0) Tx("$n", 15.0, K, Color.White) else Ic(Icons.Rounded.Add, 20, Rust) } } } } } }
}
