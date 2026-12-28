package eg.orood.app

import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.Configurator
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.util.regex.Pattern

/** بيستعمل التطبيق زي ما المستخدم بيستعمله: بيدوس ويكتب ويفتح الإشعارات. كل اختبار بيشتغل لوحده في تشغيلة جديدة */
@RunWith(AndroidJUnit4::class)
class UiTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val d = UiDevice.getInstance(ins)
    private fun say(s: String) { Log.i("OROOD", s); ins.sendStatus(0, android.os.Bundle().apply { putString("stream", "\nOROOD $s") }) }
    private fun sh(c: String) = d.executeShellCommand(c)
    private fun shot(n: String) { Thread.sleep(1200); sh("screencap -p /data/local/tmp/shot_$n.png") }
    @Before fun ready() { sh("cmd statusbar collapse"); Configurator.getInstance().waitForIdleTimeout = 0; Configurator.getInstance().waitForSelectorTimeout = 0; if (Build.VERSION.SDK_INT >= 33) runCatching { ins.uiAutomation.grantRuntimePermission("eg.orood.app", "android.permission.POST_NOTIFICATIONS") } }
    private fun start(mock: String, vararg x: Pair<String, String>) { ins.targetContext.startActivity(Intent(ins.targetContext, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK).putExtra("mock", mock).putExtra("proxy", "http://10.0.2.2:8899").apply { x.forEach { (k, v) -> putExtra(k, v) } }); assertTrue("app opened", d.wait(Until.hasObject(By.pkg("eg.orood.app")), 40000)) }
    /** ساعات صورة الشاشة اللي عند أداة الاختبار بتبقى قديمة: بنمسحها كل ثانيتين */
    private fun look(s: BySelector, ms: Long): UiObject2? { val end = System.currentTimeMillis() + ms; while (true) { d.wait(Until.findObject(s), minOf(2000, ms))?.let { return it }; if (System.currentTimeMillis() > end) return null; runCatching { ins.uiAutomation.serviceInfo = ins.uiAutomation.serviceInfo } } }
    private fun find(s: BySelector, ms: Long, what: String): UiObject2 = look(s, ms) ?: run { shot("FAIL"); d.findObjects(By.pkg("eg.orood.app")).mapNotNull { o -> runCatching { listOfNotNull(o.text, o.contentDescription).joinToString("/").take(80) }.getOrNull()?.takeIf { it.isNotBlank() } }.take(60).forEach { say("SEEN $it") }; throw AssertionError("not found: $what") }
    private fun has(t: String, ms: Long = 20000) = find(By.text(Pattern.compile(".*" + Pattern.quote(t) + ".*", Pattern.DOTALL)), ms, t)
    private fun lab(t: String, ms: Long = 20000) = find(By.desc(Pattern.compile(".*" + Pattern.quote(t) + ".*", Pattern.DOTALL)), ms, t)
    private fun is_(t: String, ms: Long = 20000) = find(By.text(t), ms, t)
    /** الشاشة ممكن تتحدث بين ما نلاقي الزرار وندوسه: بنلاقيه تاني */
    private fun tap(f: () -> UiObject2) { repeat(5) { try { f().click(); return } catch (e: androidx.test.uiautomator.StaleObjectException) { Thread.sleep(500) } }; f().click() }
    private fun tap2(f: () -> Unit) { repeat(5) { try { f(); return } catch (e: androidx.test.uiautomator.StaleObjectException) { Thread.sleep(400) } } }
    private fun tapHas(t: String, ms: Long = 20000) = tap { has(t, ms) }
    private fun tapLab(t: String, ms: Long = 20000) = tap { lab(t, ms) }
    private fun tapIs(t: String, ms: Long = 20000) = tap { is_(t, ms) }
    private fun gone(t: String, ms: Long = 10000) = assertTrue("gone: $t", d.wait(Until.gone(By.text(t)), ms))
    private fun fields(): List<UiObject2> { find(By.clazz("android.widget.EditText"), 15000, "fields"); return d.findObjects(By.clazz("android.widget.EditText")).sortedBy { it.visibleBounds.top } }
    /** i = ترتيب الخانة من فوق */
    private fun put(i: Int, t: String) { fields()[i].click(); Thread.sleep(500); fields()[i].text = t; Thread.sleep(400) }
    private fun hide() { d.pressBack(); Thread.sleep(900) }
    private fun up() { d.swipe(d.displayWidth / 2, d.displayHeight * 7 / 10, d.displayWidth / 2, d.displayHeight * 3 / 10, 25); Thread.sleep(900) }
    private fun down() { d.swipe(d.displayWidth / 2, d.displayHeight * 4 / 10, d.displayWidth / 2, d.displayHeight * 75 / 100, 25); Thread.sleep(900) }
    /** الإشعار بيوصل للنظام بعد لحظة */
    private fun active(n: Int) { val end = System.currentTimeMillis() + 6000; while (active().size != n && System.currentTimeMillis() < end) Thread.sleep(200); assertEquals("notifications", n, active().size) }
    private fun active() = ins.targetContext.getSystemService(NotificationManager::class.java).activeNotifications.filter { it.tag != null }
    private fun shade(t: String): UiObject2 { d.openNotification(); return look(By.textContains(t), 12000) ?: run { shot("FAIL"); throw AssertionError("notification: $t") } }

    /** دوسة على الإشعار: على الموبايلات القديمة الستارة بتبقى لسه بتتحرك، فممكن محتاجين دوسة تانية */
    private fun press(t: String, then: String) { repeat(4) { k -> var b = android.graphics.Rect(); tap2 { b = shade(t).visibleBounds }; d.click(b.centerX(), if (k % 2 == 0) b.centerY() else b.bottom + b.height() / 2); if (look(By.text(Pattern.compile(".*" + Pattern.quote(then) + ".*", Pattern.DOTALL)), 12000) != null) return } }
    /** سعر منتج حقيقي نزل ← إشعار ← دوسة ← صفحة المنتج */
    @Test fun a_drop() {
        start("user", "route" to "mine"); has("لسه مضفتش منتجات")
        runBlocking {
            val p = API.feed("deals_feed?select=${API.COLS}&store=eq.hyperone&image=not.is.null&order=discount_pct.desc&limit=5").first(); say("PRODUCT ${p.id} ${p.price}")
            withContext(Dispatchers.Main) { app.favs = listOf(p.copy(price = p.price + 20, best = emptyList())); app.saveFavs() }; Disk.put("marks", null)
            assertEquals(1, Watcher.check()); assertEquals(0, Watcher.check()); app.loadNotes() }
        active(1); shade("السعر نزل"); shot("notif"); press("السعر نزل", "اشتري من")
        has("اشتري من"); shot("notif_opened"); tapLab("رجوع")
        has("نزل سعرها 1"); has("↓ نزل 20 ج"); shot("mine_one"); tapLab("وقّف إشعارات المنتج"); lab("شغّل إشعارات المنتج"); has("مقفول"); Thread.sleep(500)
        tapHas("الإشعارات 1"); has("السعر نزل 20 جنيه"); shot("notes_one")
    }
    @Test fun b_drop_again() { start("user", "route" to "mine"); tapLab("شغّل إشعارات المنتج"); lab("وقّف إشعارات المنتج"); tapLab("شيل من منتجاتي"); has("لسه مضفتش منتجات") }
    /** رسالة من لوحة التحكم ← إشعار والتطبيق مش مفتوح ← دوسة ← الرسالة قدامه، ومبتتكررش */
    @Test fun c_message() {
        start("user"); has("عروض متتفوتش"); Thread.sleep(3000); d.pressHome(); Thread.sleep(1500); AccMock.msg = true
        runBlocking { Watcher.inbox(); Watcher.inbox() }; active(1); shade("خصومات نهاية الأسبوع"); shot("msg_notif"); press("خصومات نهاية الأسبوع", "رسالة من الإدارة")
        has("رسالة من الإدارة"); shot("msg_sheet"); AccMock.msg = false; tapIs("حسناً"); gone("رسالة من الإدارة"); active(0)
        AccMock.msg = true; runBlocking { Watcher.inbox() }; Thread.sleep(1500); assertEquals("no repeat", 0, active().size); AccMock.msg = false
    }
    @Test fun d_card() {
        start("user", "route" to "deals"); val add = lab("ضيف لمنتجاتي", 40000); if (add.visibleBounds.bottom > d.displayHeight * 85 / 100) up()
        tapLab("ضيف لمنتجاتي"); lab("شيل من منتجاتي"); assertNull("card did not open", d.findObject(By.textContains("اشتري من"))); shot("card")
        tapIs("منتجاتي"); lab("وقّف إشعارات المنتج"); has("جرسها شغال"); tapIs("الإشعارات"); has("لسه مفيش إشعارات")
        tapIs("العروض"); lab("شيل من منتجاتي"); val before = Feed.rows.size; repeat(26) { up() }; Thread.sleep(4000); say("FEED $before -> ${Feed.rows.size}"); assertTrue("more rows", Feed.rows.size > before); shot("deals_down")
    }
    @Test fun e_search() {
        start("user"); val f = find(By.clazz("android.widget.EditText"), 20000, "search"); f.click(); Thread.sleep(500); find(By.clazz("android.widget.EditText"), 5000, "search").text = "لبن جهينة"; Thread.sleep(500); d.pressEnter()
        has("نتايج «"); lab("ضيف لمنتجاتي", 40000); shot("search"); assertTrue(Feed.rows.size > 5); tapHas("فلترة"); has("نسبة الخصم"); shot("filter"); tapIs("+20%"); tapIs("عرض النتايج"); Thread.sleep(6000); say("FILTERED ${Feed.rows.size}"); assertTrue(Feed.rows.all { (it.discountPct ?: 0.0) >= 20 })
    }
    @Test fun f_list() {
        start("user", "route" to "mine", "sec" to "list"); tapHas("ضيف طلبات للقايمة"); val f = find(By.clazz("android.widget.EditText"), 10000, "add field"); f.click(); f.text = "لبن جهينة"
        val r = has("الأرخص من", 40000); Thread.sleep(1500); shot("add"); r.click(); Thread.sleep(1500); tapIs("تم")
        has("القايمة بكام في كل متجر", 30000); tapLab("زود الكمية"); Thread.sleep(800); assertEquals(2, app.list[0].qty); tapHas("كل الطلبات عنده"); Thread.sleep(1000); shot("list_one")
    }
    @Test fun g_list_again() { start("user", "route" to "mine", "sec" to "list"); lab("قلل الكمية"); assertEquals(2, app.list[0].qty); tapLab("اتشترى"); tapHas("شيل اللي اتشترى"); has("اكتب طلبات البيت") }
    @Test fun h_signup() {
        start("out"); has("تسجيل حساب جديد"); shot("auth_login"); fields()[0].click(); Thread.sleep(1500); sh("input text 01000004521"); Thread.sleep(1500); assertEquals("01000004521", fields()[0].text); shot("typing"); hide()
        tapHas("تسجيل حساب جديد"); has("إنشاء حساب جديد"); put(0, "مستخدم تجريبي"); assertEquals("phone kept", "01000004521", fields()[1].text); fields()[2].click(); Thread.sleep(1000); sh("input text 482915"); Thread.sleep(1000); shot("typing_pin"); hide()
        put(3, "482916"); hide(); tapLow("متابعة"); has("رمز PIN غير متطابق"); shot("auth_signup"); put(3, "482915"); hide(); tapLow("متابعة")
        has("فتح تليجرام"); shot("auth_verify"); tapLab("حسابي", 30000); has("مستخدم تجريبي"); assertNull("no panel for users", d.findObject(By.text("لوحة التحكم"))); assertNull("no delete", d.findObject(By.textContains("حذف"))); shot("account")
        tapIs("تغيير رمز PIN"); has("رمز PIN الحالي"); shot("edit_pin"); d.pressBack(); Thread.sleep(1200); if (d.hasObject(By.text("رمز PIN الحالي"))) { d.pressBack(); Thread.sleep(1200) }
        tapIs("تسجيل الخروج"); has("هل تريد تسجيل الخروج"); shot("logout"); d.findObjects(By.text("تسجيل الخروج")).maxByOrNull { it.visibleBounds.top }!!.click(); if (!d.wait(Until.hasObject(By.text("تسجيل حساب جديد")), 8000)) { d.findObjects(By.text("تسجيل الخروج")).minByOrNull { it.visibleBounds.top }!!.click() }; has("تسجيل حساب جديد")
        put(0, "01000004521"); put(1, "111112"); hide(); tapLow("تسجيل الدخول"); has("غير صحيح"); put(1, "482915"); hide(); tapLow("تسجيل الدخول"); lab("حسابي", 20000)
    }
    /** الزرار ممكن يبقى له نفس اسم العنوان: بندوس اللي تحت */
    private fun tapLow(t: String) { is_(t); if (d.findObjects(By.text(t)).none { it.visibleBounds.bottom < d.displayHeight * 95 / 100 }) up(); d.findObjects(By.text(t)).maxByOrNull { it.visibleBounds.top }!!.click() }
    @Test fun i_forgot() { start("out"); tapHas("نسيت رمز PIN"); has("إعادة تعيين رمز PIN"); put(0, "01000004521"); put(1, "739154"); put(2, "739154"); hide(); tapLow("متابعة"); has("الرقم المطلوب في تليجرام"); has("47"); shot("auth_pick") }
    @Test fun i_sub() {
        start("user", "route" to "me"); tapIs("الاشتراك"); has("غير مشترك"); shot("sub"); if (d.findObject(By.text("إرسال طلب الاشتراك")) == null) up(); tapIs("إرسال طلب الاشتراك"); has("يُرجى كتابة رقم العملية")
        put(0, "01000004521"); hide(); if (d.findObject(By.text("إرسال طلب الاشتراك")) == null) up(); tapIs("إرسال طلب الاشتراك"); has("طلبك قيد المراجعة"); shot("sub_wait"); tapIs("إلغاء الطلب"); up(); has("إرسال طلب الاشتراك")
    }
    @Test fun j_admin() {
        start("admin", "route" to "admin"); has("إدارة", 30000); has("المستخدمون"); shot("ad_home")
        fun back() { tapLab("رجوع"); has("سجل العمليات"); down(); Thread.sleep(500) }
        fun low(t: String) = runCatching { d.findObject(By.text(t))!!.visibleBounds.bottom > d.displayHeight * 85 / 100 }.getOrDefault(true)
        fun sub(t: String) { has("الإدارة"); if (low(t)) up(); tapHas(t); Thread.sleep(2500) }
        sub("طلبات جديدة: 1"); is_("موافقة"); shot("ad_subs"); tapIs("موافقة"); is_("تأكيد الموافقة"); shot("ad_subs_ok"); tapIs("تأكيد الموافقة"); has("لا توجد طلبات جديدة"); up(); up(); has("إعدادات الاشتراك"); back()
        sub("بحث وإيقاف وحذف"); shot("ad_users"); tapHas("مستخدم تجريبي"); has("01000004521"); shot("ad_user"); tapIs("الاشتراك في التتبع السريع"); has("المدة من اليوم"); shot("ad_sub_edit"); if (d.findObject(By.text("حفظ الاشتراك")) == null) up(); tapIs("حفظ الاشتراك"); has("مشترك حتى"); Thread.sleep(1500); shot("ad_user_sub"); tapIs("إيقاف الحساب"); tapIs("تأكيد"); has("إلغاء إيقاف الحساب"); up(); has("حذف الحساب نهائياً"); tapLab("رجوع"); has("بحث بالاسم"); back()
        sub("إظهار وإخفاء وترتيب"); shot("ad_stores"); tapLab("كارفور"); val h = lab("ترتيب نون مينتس").visibleBounds; d.drag(h.centerX(), h.centerY(), h.centerX(), h.centerY() - h.height() * 2, 60); Thread.sleep(1200); shot("ad_drag"); tapIs("حفظ التغييرات"); has("تم الحفظ"); say("STORES " + app.stores.joinToString { it.id }); assertFalse(app.stores.any { it.id == "carrefour" }); back()
        sub("إخفاء أو تمييز منتج"); find(By.clazz("android.widget.EditText"), 8000, "search").let { it.click(); it.text = "شاي ليبتون" }; tapLab("تمييز", 30000); has("تم الحفظ"); tapLab("امسح البحث"); has("المنتجات المميزة (1)"); shot("ad_products"); back()
        sub("شريط أعلى الصفحة"); shot("ad_announce"); back(); sub("تشغيل وإيقاف والصيانة"); shot("ad_features"); back(); sub("آخر تحديث لكل متجر"); shot("ad_collectors"); back(); sub("كل تعديل تم من اللوحة"); shot("ad_log"); back()
        sub("إلى الجميع أو مستخدم محدد"); find(By.clazz("android.widget.EditText"), 8000, "body").let { it.click(); it.text = "رسالة تجريبية" }; hide(); shot("ad_send"); if (d.findObject(By.text("معاينة وإرسال")) == null) up(); tapIs("معاينة وإرسال"); has("إرسال إلى"); shot("ad_confirm"); tapIs("إرسال"); has("تم إرسال الرسالة")
        tapLab("رجوع"); tapIs("الرئيسية"); has("منتجات مميزة"); shot("home_pinned")
    }
    /** أول ٣٠ عرض من كل متجر + قايمة صور متنوعة، من سيرفرات المتاجر الحقيقية */
    @Test fun k_images() = runBlocking {
        start("user"); var bad = 0; val l = javaClass.getResource("/imgs.txt")!!.readText().lines().filter { it.startsWith("http") }; val t0 = System.currentTimeMillis()
        // رد كل متجر زي ما هو، عشان لو نوع صورة أو شهادة أمان مش مدعومة على أندرويد قديم نعرف
        withContext(Dispatchers.IO) { l.distinctBy { it.substringAfter("//").substringBefore("/") }.map { ImageStore.small(it, 400) }.plus("https://wsrv.nl/?w=400&output=webp&url=" + API.enc(l.first().removePrefix("https://"))).forEach { u -> say("RAW " + runCatching { API.http.newCall(okhttp3.Request.Builder().url(u).header("Accept", "image/webp,image/png,image/jpeg").build()).execute().use { x -> val b = x.body!!.bytes(); "${x.code} ${x.header("content-type")} ${b.size} ${x.handshake?.tlsVersion} ${if (ImageStore.decode(b, 400, true) == null) "NOT DECODED" else "ok"}" } }.getOrElse { it.toString().take(160) } + " " + u.take(70)) } }
        val r = l.map { u -> async(Dispatchers.IO) { val t = System.currentTimeMillis(); val b = ImageStore.load(u, 400); Triple(u, b, System.currentTimeMillis() - t) } }.awaitAll(); r.filter { it.second == null || it.third > 15000 }.forEach { say("IMG ${if (it.second == null) "FAIL" else "SLOW"} ${it.third}ms ${it.first}") }; bad += r.count { it.second == null }; say("IMG TOTAL ${r.count { it.second != null }} of ${r.size} in ${System.currentTimeMillis() - t0}ms")
        say("HEAP ${Runtime.getRuntime().maxMemory() shr 20}MB used ${(Runtime.getRuntime().totalMemory() - Runtime.getRuntime().freeMemory()) shr 20}MB native ${android.os.Debug.getNativeHeapAllocatedSize() shr 20}MB")
        for (s in AppState.base.map { it.first }) { val rows = API.feed(Filter(store = s, sort = "pct").path(0, 0, emptyList())); val t = System.currentTimeMillis(); val x = rows.mapNotNull { it.image }.map { u -> async(Dispatchers.IO) { val a = System.currentTimeMillis(); val b = ImageStore.load(u, 400); if (b == null) say("IMG FAIL $u"); (System.currentTimeMillis() - a) to (b != null) } }.awaitAll(); bad += x.count { !it.second }; val o = x.map { it.first }.sorted(); say("LIVE $s ${x.count { it.second }} of ${rows.size} in ${System.currentTimeMillis() - t}ms median ${o[o.size / 2]}ms max ${o.last()}ms") }
        assertEquals(0, bad)
    }
}
