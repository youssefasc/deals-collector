package eg.orood.app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import android.provider.Settings
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.SystemBarStyle
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.*
import androidx.lifecycle.compose.LifecycleResumeEffect
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    /** خط الموبايل الكبير بيكبر التطبيق لحد ٣٥٪ بس، عشان الشاشات متتكسرش */
    override fun attachBaseContext(b: Context) = super.attachBaseContext(if (b.resources.configuration.fontScale > 1.35f) b.createConfigurationContext(Configuration().apply { fontScale = 1.35f }) else b)
    override fun onCreate(b: Bundle?) {
        super.onCreate(b); if (resources.configuration.smallestScreenWidthDp >= 600) requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER      // طولي على الموبايل، وبيلف على التابلت، زي الآيفون والآيباد
        // زراير النظام التلاتة ليها خلفية بيضا خفيفة عشان متدخلش في الكلام اللي تحتها، والموبايلات اللي بالسحب من غير خلفية
        val nav = if (Settings.Secure.getInt(contentResolver, "navigation_mode", 0) == 2) 0 else 0xd9ffffff.toInt(); enableEdgeToEdge(SystemBarStyle.light(0, 0), SystemBarStyle.light(nav, nav))
        if (BuildConfig.MOCK) Debug.setup(intent); if (b == null) route(intent)
        setContent { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { MaterialTheme(lightColorScheme(primary = Deep, surface = Color.White, background = Bg)) { Root() } } }
        // على أندرويد ٨ النظام بيختار أول خانة كتابة لوحده، فالكيبورد كان بيفتح مع التطبيق
        findViewById<ViewGroup>(android.R.id.content).apply { descendantFocusability = ViewGroup.FOCUS_BEFORE_DESCENDANTS; isFocusable = true; isFocusableInTouchMode = true; defaultFocusHighlightEnabled = false; requestFocus() }
    }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); route(i) }
    private fun route(i: Intent?) { val u = i?.data ?: return; if (u.scheme != "orood") return; if (u.host == "p") u.lastPathSegment?.let { app.openItem(it) } else if (u.host == "notes") { app.tab = Tab.MINE; app.stacks[Tab.MINE]!!.clear(); app.showList = false; app.mine = "notes" } }
}
/** فتح شاشة معينة لصور المراجعة — نسخة الاختبار بس */
object Debug { fun setup(i: Intent?) { val m = i?.getStringExtra("mock") ?: return; API.proxy = i.getStringExtra("proxy"); AccMock.on = true; AccMock.mode = m; AccMock.msg = i.hasExtra("msg"); acc.mock()
    when (val r = i.getStringExtra("route") ?: "home") { "home" -> {}; "deals" -> app.openDeals(); "cats" -> app.tab = Tab.CATS; "stores" -> app.tab = Tab.STORES; "mine" -> { app.tab = Tab.MINE; i.getStringExtra("sec")?.let { if (it == "list") app.showList = true else app.mine = it } }; "me" -> app.go(Route.Me); "sub" -> { app.go(Route.Me); app.go(Route.Sub) }; "admin" -> { app.go(Route.Me); app.go(Route.Admin) }
        else -> if (r.startsWith("p/")) app.go(Route.Item(r.drop(2), null)) else if (r.startsWith("a/")) { app.go(Route.Me); app.go(Route.Admin); app.go(if (r == "a/user") Route.User(7) else Route.Page(r.drop(2))) } }
    if (i.hasExtra("seed")) main.launch { seed() } }
    suspend fun seed() {
        suspend fun f(q: String, n: Int) = runCatching { API.feed("search?q=${API.enc(q)}&sort=rel&limit=$n&offset=0") }.getOrDefault(emptyList()).map { it.copy(best = emptyList()) }
        if (app.cmp.isEmpty()) app.refresh(); val x = f("قهوة", 4); val mol = runCatching { API.products(listOf("noon_minutes:Z4511A400F5CE1B36996EZ-1", "breadfast:42373819", "spinneys:461487", "breadfast:1018754", "breadfast:1018625")) }.getOrDefault(emptyList())
        app.fam = emptyMap(); app.bases = emptyMap(); app.favs = mol + x.mapIndexed { i, p -> if (i == 1) p.copy(price = p.price + 15) else p }; if (x.size > 2) app.muted = setOf(x[2].id); app.loadFam()
        if (x.size > 3) { fun n(k: String, p: Product, o: Double, h: Double, s: String) = Note(k, p.id, p.id, p.title, p.image, s, p.store, p.price, o, at = System.currentTimeMillis() - (h * 3600_000).toLong(), read = h > 5)
            app.notes = listOf(n("drop", x[1], x[1].price + 15, .4, x[1].store), n("cheaper", x[0], x[0].price + 6.5, 2.0, "carrefour"), n("back", x[3], x[3].price, 27.0, x[3].store)) }
        val l = ArrayList<ListItem>(); for (q in listOf("لبن جهينة كامل الدسم 1 لتر", "زيت كريستال", "ارز الضحى", "شاي ليبتون", "تونة صن شاين")) f(q, 20).firstOrNull { (app.cmp[it.id]?.first ?: 0) >= 3 }?.let { l.add(ListItem(it, if (q.startsWith("لبن")) 2 else 1)) }; app.list = l; app.loadOffers()
    } }

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun Root() {
    val boss = acc.user?.admin == true; val holder = rememberSaveableStateHolder()
    LifecycleResumeEffect(Unit) { app.tick++; main.launch { acc.boot(); app.refresh(false) }; main.launch { Watcher.check(); app.loadNotes() }; onPauseOrDispose { main.launch { acc.push() } } }
    LifecycleResumeEffect("live") { val j = main.launch { while (true) { delay(300_000); if (acc.user != null) acc.boot() } }; onPauseOrDispose { j.cancel() } }      // رسالة الإدارة توصل والتطبيق مفتوح
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    LaunchedEffect(acc.user?.id) { if (acc.user != null && Notifier.needAsk() && !AccMock.on && Disk.raw("asked") == null) { Disk.put("asked", "1"); ask.launch(Manifest.permission.POST_NOTIFICATIONS) } }
    Box(Modifier.fillMaxSize().background(Bg)) {
        if (app.mustUpdate && !boss) Block(Icons.Outlined.SystemUpdate, "يتوفر تحديث جديد", "يُرجى تحديث التطبيق للمتابعة.", "تحديث التطبيق") { openUrl(APK) }
        else if (app.maintenance != null && !boss && acc.user != null) Block(Icons.Outlined.Build, "صيانة مؤقتة", app.maintenance!!)
        else if (acc.user == null) AuthScreen()
        else {
            val s = app.stacks[app.tab]!!; val r = s.lastOrNull(); BackHandler(r != null || app.tab != Tab.HOME) { app.back() }
            holder.SaveableStateProvider("${app.tab}/${s.size}/${r?.let { if (it is Route.Item) it.id else it.toString() }}") { Screen(app.tab, r) }
            if (r !is Route.Item) Bar(Modifier.align(Alignment.BottomCenter))
            if (acc.messages.isNotEmpty()) ModalBottomSheet({ main.launch { acc.seen() } }, containerColor = Bg) { MessagesSheet(acc.messages) }
        }
        app.toast?.let { Box(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().imePadding().padding(bottom = 96.dp, start = 20.dp, end = 20.dp).clip(RoundedCornerShape(12.dp)).background(Dark).padding(horizontal = 18.dp, vertical = 10.dp)) { Tx(it, 14.0, c = Color.White, center = true) } }
    }
}
const val APK = "https://raw.githubusercontent.com/youssefasc/deals-collector/android-out/Orood.apk"
@Composable fun Block(i: ImageVector, t: String, s: String, b: String? = null, f: () -> Unit = {}) = Column(Modifier.fillMaxSize().padding(30.dp), Arrangement.spacedBy(14.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { Ic(i, 52, Deep); Tx(t, 22.0, K); Tx(s, 15.0, M, Mute, center = true); if (b != null) BigButton(b, m = Modifier.widthIn(max = 260.dp), f = f) }
@Composable fun Screen(t: Tab, r: Route?) = when (r) {
    null -> when (t) { Tab.HOME -> HomeScreen(); Tab.DEALS -> FeedScreen(); Tab.CATS -> CatsScreen(); Tab.STORES -> StoresScreen(); Tab.MINE -> MineScreen() }
    is Route.Market -> MarketScreen(); is Route.Item -> ItemScreen(r.id, r.p); is Route.Me -> MeScreen(); is Route.Sub -> SubScreen(); is Route.Admin -> AdminHome(); is Route.Page -> AdminPage(r.p); is Route.User -> AdminUser(r.id); is Route.Send -> AdminSend(r.id to r.name)
}
@Composable private fun Bar(m: Modifier) = Row(m.navigationBarsPadding().padding(horizontal = 14.dp, vertical = 8.dp).fillMaxWidth().shadow(14.dp, RoundedCornerShape(34.dp), spotColor = Color(0x33000000)).clip(RoundedCornerShape(34.dp)).background(Color.White.copy(alpha = .97f)).border(1.dp, Hair, RoundedCornerShape(34.dp)).padding(5.dp)) {
    listOf(Triple(Tab.HOME, "الرئيسية", Icons.Rounded.Home), Triple(Tab.DEALS, "العروض", Icons.Rounded.Bolt), Triple(Tab.CATS, "الأقسام", Icons.Rounded.GridView), Triple(Tab.STORES, "المتاجر", Icons.Rounded.Storefront), Triple(Tab.MINE, "منتجاتي", Icons.Rounded.Notifications)).forEach { (t, n, i) -> val on = app.tab == t
        Column(Modifier.weight(1f).press { if (on) app.stacks[t]!!.clear() else app.tab = t }.semantics(true) { role = Role.Tab }.clip(RoundedCornerShape(30.dp)).background(if (on) hex(0xf1f2f5) else Color.Transparent).padding(vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box { Ic(i, 26, if (on) Deep else Ink); if (t == Tab.MINE && app.unread > 0) Box(Modifier.align(Alignment.TopEnd).offset(7.dp, (-4).dp).defaultMinSize(18.dp, 18.dp).clip(CircleShape).background(hex(0xff3b30)).padding(horizontal = 4.dp), Alignment.Center) { Text("${app.unread}", color = Color.White, fontSize = 11.sp, lineHeight = 14.sp) } }
            Tx(n, 10.5, c = if (on) Deep else Ink, lines = 1) } }
}
