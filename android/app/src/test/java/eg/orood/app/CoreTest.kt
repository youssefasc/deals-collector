package eg.orood.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** نفس اختبارات نسخة الآيفون بالظبط، عشان النسختين يحسبوا نفس الحسبة */
class CoreTest {
    @Test fun sizesMatchSite() {
        val a = JSONArray(javaClass.getResource("/fixture.json")!!.readText()); val bad = ArrayList<String>()
        for (j in a.objs()) { val t = j.getString("t"); val s = sizeOf(t)?.label ?: ""; val u = unitPrice(t, j.getDouble("p")) ?: ""; if (s != j.getString("s") || u != j.getString("u")) bad.add("$t | ${j.getString("s")} ≠ $s | ${j.getString("u")} ≠ $u") }
        println("SIZES ${a.length()} bad ${bad.size}"); bad.take(20).forEach { println("BAD $it") }; assertEquals(0, bad.size)
    }
    @Test fun lenientDecode() {
        val r = API.rows("""[{"id":"a:1","store":"a","title":"x","price":"12.5","list_price":25,"discount_pct":null,"best":{"id":"b:1","store":"b","title":"x","price":10,"discount_pct":20}},{"bad":1}]""")
        assertEquals(1, r.size); assertEquals(50, r[0].pct); assertEquals("b:1", cheapTop(r).first().id); assertNull(r[0].discountPct); assertNull(r[0].image)
        val b = JSONArray(r.json().toString()).products(); assertEquals(25.0, b[0].listPrice!!, 0.0); assertNull(b[0].image)
    }
    @Test fun queries() {
        assertEquals("deals_feed?select=${API.COLS}&store=eq.talabat&order=discount_pct.desc.nullslast&limit=30&offset=0", Filter(store = "talabat", sort = "pct").path(0, 0, listOf("a")))
        assertEquals("search?q=%D9%84%D8%A8%D9%86%20%D8%AC&sort=rel&limit=30&offset=30&stores=a%2Cb&pct=20", Filter(q = "لبن ج", sort = "rel", stores = listOf("a", "b"), pct = 20).path(30, 10, emptyList()))
        assertEquals("deals_feed?select=${API.COLS}&or=(discount_pct.gte.10,drop_pct.gt.0)&order=last_change.desc&limit=30&offset=0&store=in.(a,b)", Filter().path(0, 10, listOf("a", "b")))
        assertEquals(1798119573000L, parseDate("2026-12-24T13:39:33.3591+00:00")); assertNull(parseDate(null))
    }
    @Test fun numbers() {
        assertEquals("1,905", fmt(1904.6)); assertEquals("12.50", money(12.5)); assertEquals("12", money(12.0)); assertEquals("", fmt(null)); assertEquals("0.25", money(0.25))
        assertEquals("من 5 د", ago(System.currentTimeMillis() - 5 * 60_000 - 500)); assertEquals("من 3 يوم", ago(System.currentTimeMillis() - 3 * 86400_000L - 500))
    }
    @Test fun accountHelpers() {
        assertEquals("01012345678", Acc.phone("+20 101 234 5678")); assertEquals("01012345678", Acc.phone("٠١٠١٢٣٤٥٦٧٨")); assertEquals("01012345678", Acc.phone("00201012345678")); assertTrue(Acc.validPhone("01512345678")); assertFalse(Acc.validPhone("01312345678"))
        assertTrue(newer("1.10.0", "1.9.2")); assertFalse(newer("1.3.0", "1.3.0")); assertTrue(newer("1.3.1", "1.3"))
        fun q(i: String) = Product(i, "talabat", "x", price = 5.0)
        val a = Saved(listOf(q("a"), q("b")), setOf("a"), mapOf("a" to 5.0), listOf(ListItem(q("l"), 2))); val b = Saved(listOf(q("b"), q("c")), setOf("b", "c"), mapOf("c" to 4.0), listOf(ListItem(q("l")), ListItem(q("m"))))
        val j = Saved.join(a, b); assertEquals(listOf("a", "b", "c"), j.favs.map { it.id }); assertEquals(setOf("a", "c"), j.muted); assertEquals(4.0, j.bases["c"]!!, 0.0); assertEquals(listOf(2, 1), j.list.map { it.qty })
        val back = Saved.of(JSONObject(j.json().toString())); assertEquals(j.favs.map { it.id }, back.favs.map { it.id }); assertEquals(j.muted, back.muted); assertEquals(j.bases, back.bases); assertEquals(j.list.map { it.qty }, back.list.map { it.qty }); assertEquals(0, Saved.of(JSONObject("{}")).favs.size)
        // حساب محفوظ من الآيفون بيتقرا هنا زي ما هو
        val ios = Saved.of(JSONObject("""{"favs":[{"id":"talabat:1","store":"talabat","title":"لبن","price":45.5,"fake_discount":false,"in_stock":true,"best":[]}],"muted":["talabat:1"],"bases":{"talabat:1":50},"list":[{"p":{"id":"x:1","store":"spinneys","title":"زيت","price":90},"qty":3,"done":true}]}"""))
        assertEquals(45.5, ios.favs[0].price, 0.0); assertEquals(50.0, ios.bases["talabat:1"]!!, 0.0); assertEquals(3, ios.list[0].qty); assertTrue(ios.list[0].done)
        // منتج متكرر في بيانات الحساب ميوقعش الشاشة
        val dup = Saved.of(J("favs" to arr(listOf(q("a").json(), q("a").json(), q("b").json())), "list" to arr(listOf(ListItem(q("l")).json(), ListItem(q("l")).json())))); assertEquals(listOf("a", "b"), dup.favs.map { it.id }); assertEquals(1, dup.list.size); assertEquals(1, marketSort(listOf(q("a"), q("a")), "pct", "talabat").size)
        Hide.ids = setOf("a"); Hide.stores = setOf("noon"); assertEquals(listOf("b", "c"), cheapTop(j.favs).map { it.id }); Hide.ids = emptySet(); Hide.stores = emptySet()
    }
    private fun p(id: String, pr: Double, stock: Boolean = true, store: String = "talabat", seen: Double = 1.0) = Product(id, store, "x", price = pr, inStock = stock, lastSeen = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.ENGLISH).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(System.currentTimeMillis() - (seen * 86400_000).toLong())))
    private fun k(n: List<Note>) = n.map { it.kind + ":" + it.open }
    @Test fun drops() {
        val f = listOf(p("a", 100.0), p("b", 50.0)); var (d, m) = Watcher.diff(f, emptyMap(), mapOf("a" to listOf(p("a", 90.0)), "b" to listOf(p("b", 50.0, false))))
        assertEquals(listOf("drop:a"), k(d)); assertEquals(100.0, d[0].old, 0.0); assertEquals("📉 السعر نزل 10 جنيه في طلبات مارت", d[0].head); assertEquals("بقى 90 ج بدل 100 ج", d[0].sub)
        fun go(fam: Map<String, List<Product>>, mu: Set<String> = emptySet()) { val r = Watcher.diff(f, m, fam, mu); d = r.first; m = r.second.mapValues { Mark.of(JSONObject(it.value.json().toString())) } }
        go(mapOf("a" to listOf(p("a", 90.0)), "b" to listOf(p("b", 45.0)))); assertEquals(listOf("back:b"), k(d)); assertTrue(d[0].sub.contains("وكان 50"))
        go(mapOf("a" to listOf(p("a", 89.75)))); assertEquals(listOf("drop:a"), k(d)); assertTrue(d[0].head.contains("0.25")); assertEquals(true, m["b"]?.stock)
        go(mapOf("a" to listOf(p("a", 80.0)), "b" to listOf(p("b", 40.0))), setOf("a")); assertEquals(listOf("drop:b"), k(d))
        assertEquals(d[0].head, Note.of(JSONObject(d[0].json().toString()))!!.head)
    }
    @Test fun oneProductManyStores() {
        val f = listOf(p("n", 520.0, store = "noon_minutes")); fun g(n: Double, b: Double, s: Double?, ss: Boolean = true) = mapOf("n" to listOfNotNull(p("n", n, store = "noon_minutes"), p("b", b, store = "breadfast"), s?.let { p("s", it, ss, "spinneys") }))
        var (d, m) = Watcher.diff(f, emptyMap(), g(520.0, 520.0, 470.0)); assertTrue(d.isEmpty())
        fun go(fam: Map<String, List<Product>>, past: List<Note> = emptyList()) { val r = Watcher.diff(f, m, fam, past = past); d = r.first; m = r.second }
        go(g(520.0, 500.0, 470.0)); assertEquals(listOf("drop:b"), k(d)); assertEquals("بقى 500 ج بدل 520 ج · الأرخص سبينيس 470 ج", d[0].sub)
        go(g(510.0, 490.0, 460.0)); assertEquals(listOf("drop:s"), k(d)); assertTrue(d[0].sub.endsWith("أرخص متجر"))
        go(g(510.0, 490.0, 460.0, false)); assertTrue(d.isEmpty()); assertEquals(490.0, m["n"]!!.low!!, 0.0)
        go(g(510.0, 490.0, 460.0)); assertEquals(listOf("cheaper:s"), k(d)); assertEquals("💡 أرخص في سبينيس بـ 30 جنيه", d[0].head); assertEquals("460 ج بدل 490 ج في بريد فاست", d[0].sub); val past = d
        go(g(510.0, 490.0, 460.0, false)); go(g(510.0, 490.0, 460.0), past); assertTrue(d.isEmpty())
        val three = listOf(p("n", 520.0, store = "noon_minutes"), p("b", 520.0, store = "breadfast"), p("s", 470.0, store = "spinneys"), p("q", 9.0)); val fam = mapOf("n" to g(520.0, 520.0, 470.0)["n"]!!, "q" to listOf(p("q", 9.0)))
        val (fv, mu) = Watcher.merge(three, fam, setOf("n", "q")); assertEquals(listOf("n", "q"), fv.map { it.id }); assertEquals(470.0, fv[0].price, 0.0); assertEquals(setOf("q"), mu)
        assertEquals(470.0, Watcher.base(three[0], fam["n"]!!), 0.0); assertEquals(520.0, Watcher.base(three[0], g(500.0, 520.0, 470.0)["n"]!!), 0.0)
    }
    /** «المتغير بس»: كل الموبايلات بتطلب نفس الفترة، والأسعار بتتطبق صح */
    @Test fun changesOnly() {
        val t = parseDate("2026-12-25T00:32:10")!!; assertEquals("2026-12-25T00:15:00Z", Watcher.window(t)); assertEquals(Watcher.window(t), Watcher.window(t + 2 * 60_000)); assertEquals("2026-12-25T00:00:00Z", Watcher.window(parseDate("2026-12-25T00:24:59")!!))
        val base = listOf(p("a", 100.0), p("b", 90.0, store = "spinneys"), p("c", 80.0, store = "carrefour")); val r = Watcher.apply(base, mapOf("b" to Product("b", "", "", price = 70.0, inStock = true, lastSeen = "2026-12-25T00:20:00"), "c" to Product("c", "", "", price = 0.0, inStock = false, lastSeen = "2026-12-25T00:20:00")))
        assertEquals(listOf(100.0, 70.0, 80.0), r.map { it.price }); assertEquals(listOf(true, true, false), r.map { it.inStock }); assertEquals(listOf("talabat", "spinneys", "carrefour"), r.map { it.store }); assertEquals("x", r[1].title)
        val (d, _) = Watcher.diff(listOf(base[0]), mapOf("a" to Mark(100.0, true, mapOf("a" to 100.0, "b" to 90.0, "c" to 80.0), 80.0, "carrefour")), mapOf("a" to r)); assertEquals(listOf("drop:b"), k(d))
    }
    @Test fun shoppingTotals() {
        val l = listOf(ListItem(p("a", 10.0), 2), ListItem(p("b", 30.0)), ListItem(p("c", 5.0), 1, true), ListItem(p("d", 7.0, false)))
        val o = mapOf("a" to listOf(p("a", 10.0), p("a2", 8.0, store = "carrefour")), "b" to listOf(p("b", 30.0), p("b2", 33.5, store = "carrefour"), p("b3", 1.5, false, "noon_minutes")), "d" to listOf(p("d", 7.0, false)))
        val r = shopSums(l, o, listOf("carrefour", "talabat", "noon_minutes")); assertEquals(listOf("carrefour", "talabat"), r.sums.map { it.id }); assertEquals(listOf(49.5, 50.0), r.sums.map { it.total }); assertTrue(r.sums.all { it.missing.isEmpty() })
        assertEquals(46.0, r.split, 0.0); assertEquals(setOf("carrefour", "talabat"), r.splitStores); assertEquals(listOf("d"), r.none.map { it.id })
        val q = shopSums(l.take(2), mapOf("a" to o["a"]!!, "b" to listOf(p("b", 30.0))), listOf("carrefour", "talabat")); assertEquals(listOf("talabat", "carrefour"), q.sums.map { it.id }); assertEquals(listOf("b"), q.sums[1].missing.map { it.id }); assertEquals(16.0, q.sums[1].total, 0.0)
    }
}
