package eg.orood.app

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/** الاشتراك في التتبع السريع. كل القرارات في السيرفر، والشاشة بتعرض وبتبعت الطلب بس */
class SubInfo(j: JSONObject?) { val active = j?.optBoolean("active") == true; val until = parseDate(j?.str("until")); val limit = j?.num("limit")?.toInt(); val used = j?.optInt("used") ?: 0
    val state get() = if (!active) "غير مشترك" else until?.let { "مشترك حتى " + day(it) } ?: "مشترك بدون تاريخ انتهاء" }
fun everyText(s: Int): String { if (s <= 0) return "جارٍ القياس"; if (s < 60) return if (s < 11) "كل ${maxOf(s, 3)} ثوانٍ" else "كل $s ثانية"; val m = Math.round(s / 60.0).toInt(); return if (m == 1) "كل دقيقة" else if (m == 2) "كل دقيقتين" else if (m < 11) "كل $m دقائق" else "كل $m دقيقة" }
@Composable private fun Speeds(a: JSONArray?) = Column(Modifier.box()) { a.objs().forEachIndexed { i, r -> if (i > 0) Rule(); Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.weight(1f)) { StoreTag(r.optString("store")) }; Tx(if (r.optBoolean("on")) everyText(r.optInt("secs")) else "متوقفة مؤقتاً", 14.0, X) } } }
@Composable private fun Num(label: String, hint: String, v: String, max: Int = 4, set: (String) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { Tx(label, 15.0, X)
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { BasicTextField(v, { set(Acc.digits(it).take(max)) }, Modifier.fillMaxWidth().semantics { contentDescription = label }, textStyle = ty(17.0).copy(textAlign = TextAlign.Start), singleLine = true, cursorBrush = SolidColor(Deep), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)) { f -> Box(Modifier.fillMaxWidth().box(14, line = hex(0xe3e6ec), w = 1.5).height(54.dp).padding(horizontal = 16.dp), Alignment.CenterStart) { if (v.isEmpty()) Tx(hint, 17.0, c = Mute); f() } } } }

@Composable fun SubScreen() { var j by remember { mutableStateOf<JSONObject?>(null) }; var ref by remember { mutableStateOf("") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }
    suspend fun go(act: String, a: JSONObject = JSONObject()) { busy = act != "get"; val r = runCatching { acc.call("sub", J("act" to act, "a" to a)) }.getOrNull(); busy = false; if (r == null) { err = Acc.OFFLINE; return }; val s = r.obj("sub"); if (s == null) { err = Acc.text(r); return }; j = s; err = null; if (act == "request") { ref = ""; app.say("تم إرسال الطلب") } }
    LaunchedEffect(Unit) { go("get") }
    Frame("الاشتراك", { go("get") }) { val d = j; if (d == null) { item { ErrorLine(err) }; if (err == null) item { Box(Modifier.fillMaxWidth().padding(60.dp), Alignment.Center) { CircularProgressIndicator(color = Deep) } }; return@Frame }
        val s = SubInfo(d); val q = d.obj("req"); val wait = q?.str("state") == "new"
        item { Row(Modifier.fillMaxWidth().box().padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Box(Modifier.size(54.dp).clip(CircleShape).background(if (s.active) Mint else Peach), Alignment.Center) { Ic(Icons.Outlined.Bolt, 28, if (s.active) Green else Rust) }; Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { Tx("التتبع السريع", 20.0, K); Tx(s.state, 14.0, X, if (s.active) Green else Mute); if (s.active) Tx("المنتجات المتابَعة بسرعة: ${s.used}" + (s.limit?.let { " من $it" } ?: ""), 13.0, c = Mute) } } }
        item { Column(Modifier.box()) { RowItem(Icons.Outlined.Autorenew, "مراجعة متواصلة", "تُراجع أسعار منتجاتك في «منتجاتي» طوال اليوم", end = {}); Rule(); RowItem(Icons.AutoMirrored.Outlined.Send, "إشعار فوري على تليجرام", "عند تغير السعر، أو نفاد المنتج، أو توفره من جديد", end = {}); Rule(); RowItem(Icons.Outlined.Storefront, "في أكثر من متجر", "يُتابَع المنتج نفسه في كل متجر متاح يبيعه", end = {}) } }
        if (q?.str("state") == "no") item { ErrorLine("لم تتم الموافقة على طلبك السابق." + (q.str("note")?.let { " $it" } ?: "")) }
        if (wait) item { Column(Modifier.fillMaxWidth().box().padding(14.dp), Arrangement.spacedBy(8.dp)) { Tx("طلبك قيد المراجعة", 17.0, K); Tx("بيانات التحويل: ${q!!.optString("ref")}", 13.5, M, Mute); Tx("أُرسل ${ago(parseDate(q.str("at")))}", 13.5, M, Mute); Box(Modifier.press(on = !busy) { main.launch { go("cancel") } }.heightIn(min = 44.dp), Alignment.Center) { Tx("إلغاء الطلب", 14.5, X, Red) } } }
        else if (d.optBoolean("open") && (!s.active || s.until != null)) { item { Tx(if (s.active) "تجديد الاشتراك" else "طلب الاشتراك", 17.0, K) }
            item { Column(Modifier.box()) { Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp).heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) { Tx("السعر", 15.0, m = Modifier.weight(1f)); Tx("${money(d.num("price") ?: 0.0)} جنيه / شهر", 17.0, K, Deep) }; Rule()
                Row(Modifier.fillMaxWidth().padding(start = 14.dp, top = 10.dp, bottom = 10.dp)) { Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Tx("بيانات التحويل", 12.5, c = Mute); SelectionContainer { Tx(d.optString("pay"), 15.0, X) } }; Box(Modifier.press("نسخ بيانات التحويل") { (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("", d.optString("pay"))); app.say("تم النسخ") }.size(48.dp), Alignment.Center) { Ic(Icons.Outlined.ContentCopy, 21, Rust) } } } }
            item { Field("رقم العملية أو الرقم المحوَّل منه", "بعد إتمام التحويل", ref) { ref = it } }; item { ErrorLine(err) }
            item { BigButton("إرسال طلب الاشتراك", busy) { if (ref.trim().length < 4) err = Acc.text(J("e" to "sub_ref")) else main.launch { go("request", J("ref" to ref)) } } }
            item { Tx("تُراجع الإدارة الطلب، ويصلك إشعار عند تفعيله.", 12.5, M, Mute) }
        } else if (!s.active) item { Box(Modifier.fillMaxWidth().box().padding(16.dp), Alignment.Center) { Tx("الاشتراك غير متاح حالياً. يُرجى المحاولة لاحقاً.", 14.5, c = Mute, center = true) } }
        if (d.optJSONArray("speed").objs().isNotEmpty()) { item { Tx("سرعة المراجعة الحالية", 17.0, K) }; item { Speeds(d.optJSONArray("speed")) }; item { Tx("السرعة تقريبية، وتتغير حسب عدد المنتجات المتابَعة واستجابة كل متجر.", 12.5, M, Mute) } } } }

// ═════ لوحة التحكم
@Composable fun SubsAdmin() { var j by remember { mutableStateOf<JSONObject?>(null) }; var on by remember { mutableStateOf(false) }; var price by remember { mutableStateOf("") }; var pay by remember { mutableStateOf("") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; var ask by remember { mutableStateOf<Pair<Boolean, JSONObject>?>(null) }
    suspend fun load(form: Boolean) { val r = acc.admin("subs"); err = r.err(); if (err != null) return; j = r; if (form) { val c = r.obj("cfg"); on = c?.optBoolean("on") == true; price = c?.num("price")?.toInt()?.toString() ?: ""; pay = c?.str("pay") ?: "" } }; LaunchedEffect(Unit) { load(true) }
    @Composable fun Btn(t: String, c: Color, ok: Boolean, r: JSONObject, m: Modifier) = Box(m.press { ask = ok to r }.box(13, if (ok) c else Color.White, if (ok) null else hex(0xf3c4bf), 1.5).height(46.dp), Alignment.Center) { Tx(t, 15.0, K, if (ok) Color.White else c) }
    Frame("الاشتراكات", { load(true) }) { item { ErrorLine(err) }; val d = j; if (d == null) { if (err == null) item { Box(Modifier.fillMaxWidth().padding(60.dp), Alignment.Center) { CircularProgressIndicator(color = Deep) } }; return@Frame }
        val rows = d.optJSONArray("rows").objs(); val new = rows.filter { it.str("state") == "new" }; val old = rows.filter { it.str("state") != "new" }.take(10); val mem = d.optJSONArray("members").objs()
        item { H("طلبات جديدة (${new.size})") }; if (new.isEmpty()) item { Tx("لا توجد طلبات جديدة", 13.0, M, Mute) }
        new.forEach { r -> item { Column(Modifier.fillMaxWidth().box().padding(14.dp), Arrangement.spacedBy(8.dp)) { Row { Tx(r.optString("name"), 16.0, K, m = Modifier.weight(1f)); Tx("${money(r.num("price") ?: 0.0)} جنيه", 15.0, K, Deep) }; Tx("\u2066${r.optString("phone")}\u2069 · ${ago(parseDate(r.str("at")))}", 12.5, M, Mute); SelectionContainer { Tx("بيانات التحويل: ${r.optString("ref")}", 14.5) }; Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { Btn("موافقة", Green, true, r, Modifier.weight(1f)); Btn("رفض", Red, false, r, Modifier.weight(1f)) } } } }
        item { H("المشتركون (${mem.size})") }; if (mem.isEmpty()) item { Tx("لا يوجد مشتركون", 13.0, M, Mute) } else item { Column(Modifier.box()) { mem.forEachIndexed { i, m -> if (i > 0) Rule(); RowItem(null, m.optString("name"), (parseDate(m.str("until"))?.let { "حتى " + day(it) } ?: "بدون تاريخ انتهاء") + " · ${m.optInt("used")} منتج") { app.go(Route.User(m.optInt("id"))) } } } }
        item { H("سرعة التتبع الحالية") }; item { Speeds(d.optJSONArray("speed")) }; item { Tx("كلما زاد عدد المنتجات المتابَعة، أصبحت المراجعة أبطأ للجميع.", 13.0, M, Mute) }
        item { H("إعدادات الاشتراك") }; item { Column(Modifier.box()) { Switcher("استقبال طلبات الاشتراك", "عند الإيقاف لا يظهر السعر للمستخدمين", on) { on = it } } }; item { Num("سعر الشهر بالجنيه", "50", price, 5) { price = it } }
        item { Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { Tx("بيانات التحويل", 15.0, X); Area(pay, "مثال: فودافون كاش أو إنستاباي مع الرقم والاسم", 2, 5) { pay = it.take(300) } } }
        item { BigButton("حفظ الإعدادات", busy) { busy = true; main.launch { val r = acc.admin("sub_cfg", J("on" to on, "price" to price, "pay" to pay)); busy = false; err = r.err(); if (err == null) app.say("تم الحفظ") } } }; item { ErrorLine(err) }
        if (old.isNotEmpty()) { item { H("طلبات سابقة") }; item { Column(Modifier.box()) { old.forEachIndexed { i, r -> if (i > 0) Rule(); val ok = r.str("state") == "ok"; Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Tx(r.optString("name"), 14.5, X); Tx("${r.optString("ref")} · ${ago(parseDate(r.str("at")))}", 12.0, M, Mute) }; Tag(if (ok) "تمت الموافقة" else "مرفوض", if (ok) Mint else Rose, if (ok) Green else Red) } } } } } }
    ask?.let { (ok, r) -> Ask(if (ok) "الموافقة على الاشتراك" else "رفض الطلب", if (ok) "سيتم تفعيل اشتراك «${r.optString("name")}» لمدة شهر. تأكد من وصول التحويل أولاً." else "سيصل إشعار إلى «${r.optString("name")}» بعدم الموافقة.", if (ok) "تأكيد الموافقة" else "تأكيد الرفض", !ok, { ask = null }) { main.launch { val x = acc.admin(if (ok) "sub_ok" else "sub_no", J("id" to r.optInt("id"), "days" to 30)); err = x.err(); if (err == null) { app.say("تم التنفيذ"); load(false) } } } } }

/** تفعيل اشتراك مستخدم بأي مدة وأي عدد */
@OptIn(ExperimentalLayoutApi::class)
@Composable fun SubEdit(id: Int, name: String, now: SubInfo, done: () -> Unit) { var days by remember { mutableStateOf("30") }; var open by remember { mutableStateOf(now.active && now.until == null) }; var limit by remember { mutableStateOf(now.limit?.toString() ?: "") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; var ask by remember { mutableStateOf(false) }
    fun run(a: String, b: JSONObject) { busy = true; main.launch { val r = acc.admin(a, b); busy = false; err = r.err(); if (err == null) { app.say("تم التنفيذ"); done() } } }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp).navigationBarsPadding().imePadding(), Arrangement.spacedBy(14.dp)) { Column { Tx("اشتراك $name", 21.0, K); Tx(now.state, 14.0, M, Mute) }; Tx("المدة من اليوم", 15.0, X)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) { listOf("1" to "يوم", "7" to "أسبوع", "30" to "شهر", "90" to "3 شهور", "365" to "سنة").forEach { (k, t) -> Chip(t, !open && days == k) { days = k; open = false } }; Chip("بدون نهاية", open) { open = true } }
        if (!open) Num("عدد الأيام", "30", days) { days = it }; Num("أقصى عدد منتجات", "مفتوح", limit) { limit = it }; Tx("اترك العدد فارغاً ليكون مفتوحاً.", 12.5, M, Mute); ErrorLine(err)
        BigButton(if (now.active) "حفظ الاشتراك" else "تفعيل الاشتراك", busy) { if (!open && (days.toIntOrNull() ?: 0) < 1) err = Acc.text(J("e" to "sub_days")) else run("sub_set", J("id" to id, "days" to if (open) "" else days, "limit" to limit)) }
        if (now.active) Box(Modifier.fillMaxWidth().press { ask = true }.heightIn(min = 44.dp), Alignment.Center) { Tx("إلغاء الاشتراك", 15.0, X, Red) } }
    if (ask) Ask("إلغاء الاشتراك", "ستعود منتجات «$name» إلى التتبع العادي.", "تأكيد", true, { ask = false }) { run("fast_off", J("id" to id)) } }
