package eg.orood.app

import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

/** السيرفر الحقيقي من غير ما يعمل أي حساب — نفس اختبار الآيفون */
class LiveTest {
    @Test fun accounts() = runBlocking {
        val b = Acc.call("boot"); assertTrue(b.optBoolean("ok")); assertNotNull(b.obj("config"))
        assertEquals("bad", Acc.call("login", J("phone" to "01000000000", "pin" to "135792")).str("e"))
        val a = Acc.call("admin", J("token" to "0".repeat(64), "act" to "users", "a" to JSONObject())); assertEquals("auth", a.str("e")); assertTrue(a.isNull("rows"))
        assertEquals("auth", Acc.call("inbox", J("token" to "0".repeat(64))).str("e")); assertEquals("auth", Acc.call("save", J("token" to "0".repeat(64), "data" to Saved().json())).str("e"))
        assertEquals("forbidden", Acc.call("bot", J("key" to "x", "act" to "take")).str("e"))
        assertEquals("weak_pin", Acc.call("start", J("kind" to "signup", "phone" to "01000000000", "pin" to "123456", "name" to "تجربة")).str("e"))
        println("LIVE accounts ok")
    }
    /** لو المدير خفى منتجات، القايمة تكمل عادي ومتقفش بدري */
    @Test fun hiddenDoesNotEndTheList() = runBlocking {
        val u = Filter(sort = "pct").path(0, 0, emptyList()); val (r, n) = API.page(u); assertEquals(Filter.PAGE, n); assertEquals(Filter.PAGE, r.size)
        Hide.ids = r.take(3).map { it.id }.toSet(); val (r2, n2) = API.page(u); Hide.ids = emptySet(); assertEquals(Filter.PAGE, n2); assertTrue(r2.size < Filter.PAGE)
        println("LIVE hidden ok ${r2.size} of $n2")
    }
}
