package eg.orood.app

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Logout
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable fun Field(label: String, hint: String, v: String, phone: Boolean = false, set: (String) -> Unit) { var on by remember { mutableStateOf(false) }; val fm = LocalFocusManager.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { Tx(label, 15.0, X)
        CompositionLocalProvider(LocalLayoutDirection provides if (phone) LayoutDirection.Ltr else LayoutDirection.Rtl) {
            BasicTextField(v, { set(if (phone) Acc.phone(it) else it.take(60)) }, Modifier.fillMaxWidth().onFocusChanged { on = it.isFocused }.semantics { contentDescription = label }, textStyle = ty(17.0).copy(textAlign = TextAlign.Start), singleLine = true, cursorBrush = SolidColor(Deep),
                keyboardOptions = KeyboardOptions(keyboardType = if (phone) KeyboardType.Number else KeyboardType.Text, imeAction = ImeAction.Next)) { f -> Box(Modifier.fillMaxWidth().box(14, line = if (on) Brand else hex(0xe3e6ec), w = 1.5).height(54.dp).padding(horizontal = 16.dp), Alignment.CenterStart) { if (v.isEmpty()) Tx(hint, 17.0, c = Mute); f() } } } } }
@Composable fun PinField(label: String, pin: String, eye: Boolean = false, last: Boolean = false, set: (String) -> Unit) { var show by remember { mutableStateOf(false) }; var on by remember { mutableStateOf(false) }; val fm = LocalFocusManager.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { Row(Modifier.fillMaxWidth().heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically) { Tx(label, 15.0, X, m = Modifier.weight(1f)); if (eye) Box(Modifier.press(if (show) "إخفاء الرمز" else "إظهار الرمز") { show = !show }.size(44.dp, 36.dp), Alignment.Center) { Ic(if (show) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility, 22, Mute) } }
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            BasicTextField(androidx.compose.ui.text.input.TextFieldValue(pin, androidx.compose.ui.text.TextRange(pin.length)), { val d = Acc.digits(it.text).take(6); if (d != pin) set(d) }, Modifier.fillMaxWidth().onFocusChanged { on = it.isFocused }.semantics { contentDescription = label }, singleLine = true, cursorBrush = SolidColor(Color.Transparent),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = if (last) ImeAction.Done else ImeAction.Next), keyboardActions = KeyboardActions(onDone = { fm.clearFocus() })) { f ->
                Box { Box(Modifier.size(1.dp).alpha2(0f)) { f() }; Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) { for (i in 0 until 6) { val hot = on && i == minOf(pin.length, 5); if (i == 3) Spacer(Modifier.width(2.dp)); Box(Modifier.weight(1f).box(14, line = if (hot) Deep else hex(0xe3e6ec), w = if (hot) 2.0 else 1.5).height(54.dp), Alignment.Center) { if (i < pin.length) { if (show) Tx(pin[i].toString(), 22.0, K) else Box(Modifier.size(12.dp).clip(CircleShape).background(Ink)) } } } } } } } } }
@Composable fun Link(t: String, f: () -> Unit) = Box(Modifier.fillMaxWidth().press(f = f).heightIn(min = 44.dp), Alignment.Center) { Tx(t, 15.0, X, Rust, center = true) }

@Composable fun AuthScreen() {
    var page by rememberSaveable { mutableStateOf("login") }; var name by rememberSaveable { mutableStateOf("") }; var phone by rememberSaveable { mutableStateOf("") }; var pin by remember { mutableStateOf("") }; var again by remember { mutableStateOf("") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }
    val fm = LocalFocusManager.current; fun move(p: String) { page = p; pin = ""; again = ""; err = null }
    fun go() { err = null; fm.clearFocus()
        if (page == "signup" && name.trim().length < 2) { err = "يُرجى كتابة الاسم."; return }; if (!Acc.validPhone(phone)) { err = Acc.text(J("e" to "phone")); return }; if (pin.length < 6) { err = "يُرجى إدخال رمز PIN المكوّن من 6 أرقام."; return }
        if (page != "login" && pin != again) { err = "رمز PIN غير متطابق."; again = ""; return }
        busy = true; main.launch { try { err = if (page == "login") acc.login(phone, pin) else acc.start(if (page == "signup") "signup" else "reset", phone, pin, name); if (page != "login" && err == null) { pin = ""; again = "" } else if (page == "login" && err != null) pin = "" } finally { busy = false } } }
    if (page != "login" && acc.pending == null) androidx.activity.compose.BackHandler { move("login") }
    Column(Modifier.fillMaxSize().background(Bg).imePadding().verticalScroll(rememberScrollState())) {
        Box(Modifier.fillMaxWidth()) { HeadBg(Modifier.matchParentSize()); Row(Modifier.statusBarsPadding().padding(start = 22.dp, end = 22.dp, top = 18.dp, bottom = 22.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Res(R.drawable.logo, Modifier.size(60.dp).clip(RoundedCornerShape(16.dp))); Column { Tx("عروض متتفوتش", 24.0, K); Tx("كل عروض مصر في مكان واحد", 13.5, c = Rust) } } }
        Column(Modifier.align(Alignment.CenterHorizontally).widthIn(max = 520.dp).padding(horizontal = 22.dp, vertical = 16.dp).navigationBarsPadding(), Arrangement.spacedBy(14.dp)) {
            val p = acc.pending; if (p != null) { Verify(p) { err = it }; return@Column }
            Tx(if (page == "login") "تسجيل الدخول" else if (page == "signup") "إنشاء حساب جديد" else "إعادة تعيين رمز PIN", 25.0, K)
            if (page == "forgot") Tx("اكتب رقمك واختر رمزاً جديداً، ثم أكّد الرقم عن طريق تليجرام.", 14.0, M, Mute)
            if (page == "signup") Field("الاسم", "الاسم بالكامل", name) { name = it }
            Field("رقم الموبايل", "01xxxxxxxxx", phone, true) { phone = it }
            PinField(if (page == "login") "رمز PIN" else if (page == "signup") "رمز PIN (6 أرقام)" else "رمز PIN الجديد (6 أرقام)", pin, true, page == "login") { pin = it }
            if (page != "login") PinField("تأكيد رمز PIN", again, last = true) { again = it }
            ErrorLine(err); BigButton(if (page == "login") "تسجيل الدخول" else "متابعة", busy, m = Modifier.padding(top = 4.dp)) { go() }
            if (page == "login") { Link("نسيت رمز PIN؟") { move("forgot") }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) { Box(Modifier.weight(1f).height(1.dp).background(hex(0xdfe2e8))); Tx("ليس لديك حساب؟", 14.0, c = Mute); Box(Modifier.weight(1f).height(1.dp).background(hex(0xdfe2e8))) }
                Row(Modifier.fillMaxWidth().press { move("signup") }.box(15, line = Deep, w = 2.0).height(60.dp), Arrangement.spacedBy(9.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Ic(Icons.Outlined.PersonAddAlt, 24, Deep); Tx("تسجيل حساب جديد", 18.0, K) }
            } else Link(if (page == "signup") "لديك حساب؟ تسجيل الدخول" else "العودة إلى تسجيل الدخول") { move("login") }
        }
    }
}
@Composable private fun Verify(p: Pending, fail: (String) -> Unit) { val lo = LocalLifecycleOwner.current
    LaunchedEffect(p) { lo.repeatOnLifecycle(Lifecycle.State.RESUMED) { while (acc.pending == p) { acc.poll()?.let { fail(it); return@repeatOnLifecycle }; delay(2000) } } }
    Column { Tx("تأكيد رقم الموبايل", 25.0, K); Tx("يتم تأكيد الرقم \u2066${p.phone}\u2069 عن طريق تطبيق تليجرام", 14.0, M, Mute) }
    Column(Modifier.fillMaxWidth().box().padding(horizontal = 16.dp)) { listOf("اضغط على زر «فتح تليجرام»", "اضغط «ابدأ» ثم «مشاركة رقمي»", if (p.kind == "reset") "اختر الرقم ${p.pick} عندما يُطلب منك" else "ارجع إلى التطبيق لإتمام التسجيل").forEachIndexed { i, t -> if (i > 0) Rule(); Row(Modifier.padding(vertical = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Box(Modifier.size(30.dp).clip(CircleShape).background(Peach), Alignment.Center) { Tx("${i + 1}", 15.0, K, Rust) }; Tx(t, 15.0) } } }
    if (p.kind == "reset") Column(Modifier.fillMaxWidth().box(line = null).padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) { Tx("الرقم المطلوب في تليجرام", 13.0, c = Mute); Tx("${p.pick}", 44.0, K, Deep) }
    BigButton("فتح تليجرام", c = hex(0x1b6fa8), icon = Icons.AutoMirrored.Rounded.Send) { openUrl(p.url) }
    Row(Modifier.fillMaxWidth().box(14, line = null).height(48.dp), Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { CircularProgressIndicator(Modifier.size(18.dp), Mute, 2.dp); Tx("في انتظار التأكيد…", 14.5, c = Mute) }
    Link("تغيير الرقم") { acc.cancel() }
}
@Composable fun MessagesSheet(rows: List<AccMessage>) = Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp).navigationBarsPadding(), Arrangement.spacedBy(12.dp)) { Tx("رسالة من الإدارة", 21.0, K); rows.forEach { m -> Column(Modifier.fillMaxWidth().box(16, line = null).padding(14.dp), Arrangement.spacedBy(4.dp)) { androidx.compose.foundation.text.selection.SelectionContainer { Tx(m.body, 15.5) }; Tx(ago(m.at), 12.0, M, Mute) } }; BigButton("حسناً") { main.launch { acc.seen() } } }

// ═════ حسابي
@Composable fun Avatar(n: String, s: Int = 42) = Box(Modifier.size(s.dp).clip(CircleShape).background(Peach), Alignment.Center) { Tx(n.take(1), s * 0.4, K, Rust) }
@Composable fun RowItem(i: ImageVector?, t: String, sub: String = "", red: Boolean = false, end: (@Composable () -> Unit)? = null, f: (() -> Unit)? = null) = Row(Modifier.fillMaxWidth().then(if (f != null) Modifier.press(f = f) else Modifier).padding(horizontal = 14.dp, vertical = 7.dp).heightIn(min = 44.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    if (i != null) Box(Modifier.size(36.dp).clip(RoundedCornerShape(11.dp)).background(if (red) Rose else Peach), Alignment.Center) { Ic(i, 20, if (red) Red else Rust) }; Column(Modifier.weight(1f)) { Tx(t, 15.0, X, if (red) Red else Ink); if (sub.isNotEmpty()) Tx(sub, 12.0, M, Mute, lines = 2) }; if (end != null) end() else Chev() }
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun MeScreen() { val u = acc.user ?: return; var edit by remember { mutableStateOf<String?>(null) }; var out by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().background(Bg)) { NavHead("حسابي"); Column(Modifier.verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = bar()), Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth().box(line = null).padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Avatar(u.name, 62); Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { Tx(u.name, 20.0, K); Tx("\u2066${u.phone}\u2069", 14.0, M, Mute) } }
        if (u.admin) Column(Modifier.box()) { RowItem(Icons.Rounded.Tune, "لوحة التحكم", "إدارة المستخدمين والتطبيق") { app.go(Route.Admin) } }
        Column(Modifier.box()) { RowItem(Icons.Outlined.Bolt, "الاشتراك", "التتبع السريع لأسعار منتجاتك") { app.go(Route.Sub) } }
        Column(Modifier.box()) { RowItem(Icons.Outlined.Person, "تعديل الاسم") { edit = "name" }; Rule(); RowItem(Icons.Outlined.Lock, "تغيير رمز PIN") { edit = "pin" } }
        Column(Modifier.box()) { RowItem(Icons.AutoMirrored.Rounded.Logout, "تسجيل الخروج") { out = true } }
        Tx("يتم حفظ منتجاتك وقائمة المشتريات على حسابك، وتعود عند تسجيل الدخول من أي جهاز.", 12.5, M, Mute); Tx("النسخة ${BuildConfig.VERSION_NAME}", 12.0, M, Mute) } }
    if (out) Ask("هل تريد تسجيل الخروج؟", "", "تسجيل الخروج", true, { out = false }) { main.launch { acc.logout() } }
    edit?.let { e -> ModalBottomSheet({ edit = null }, sheetState = rememberModalBottomSheetState(true), containerColor = Bg) { EditSheet(e) { edit = null } } }
}
@Composable private fun EditSheet(e: String, close: () -> Unit) { var name by remember { mutableStateOf(acc.user?.name ?: "") }; var pin by remember { mutableStateOf("") }; var new by remember { mutableStateOf("") }; var again by remember { mutableStateOf("") }; var err by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp).navigationBarsPadding().imePadding(), Arrangement.spacedBy(14.dp)) { Tx(if (e == "name") "تعديل الاسم" else "تغيير رمز PIN", 22.0, K)
        if (e == "name") Field("الاسم", "الاسم بالكامل", name) { name = it } else { PinField("رمز PIN الحالي", pin, true) { pin = it }; PinField("رمز PIN الجديد", new) { new = it }; PinField("تأكيد رمز PIN الجديد", again, last = true) { again = it } }
        ErrorLine(err); BigButton("حفظ", busy) { err = null; val b = if (e == "name") J("pin" to null, "new_name" to name) else J("pin" to pin, "new_pin" to new)
            if (e == "pin") { if (pin.length < 6) { err = "يُرجى إدخال رمز PIN الحالي."; return@BigButton }; if (new.length < 6) { err = "يُرجى إدخال رمز PIN الجديد."; return@BigButton }; if (new != again) { err = "رمز PIN غير متطابق."; again = ""; return@BigButton } }
            busy = true; main.launch { val r = runCatching { acc.call("change", b) }.getOrNull(); busy = false; if (r == null) err = Acc.OFFLINE else if (!r.optBoolean("ok")) err = if (r.str("e") == "bad") "رمز PIN الحالي غير صحيح." else Acc.text(r) else { AccUser.of(r.obj("user"))?.let { acc.user = it; Disk.put("user", it.json().toString()) }; app.say("تم الحفظ"); close() } } } } }
@Composable fun Ask(t: String, s: String, yes: String, red: Boolean, no: () -> Unit, f: () -> Unit) = AlertDialog(no, { TextButton({ no(); f() }) { Tx(yes, 15.0, K, if (red) Red else Deep) } }, dismissButton = { TextButton(no) { Tx("إلغاء", 15.0, X, Mute) } }, title = { Tx(t, 18.0, K) }, text = if (s.isEmpty()) null else { { Tx(s, 14.5, M) } }, containerColor = Color.White)
