"""المراقبة السريعة لمنتجات المشتركين في متجر واحد (ONLY): سبينيس / هايبر وان / طلبات / نون مينتس.

بتقف في نفس طابور اللفة العادية (grocery_http._paced) وبتاخد حوالي ربع الطلبات، فالضغط على المتجر زي ما هو.
نفس الصفحات العامة ونفس طريقة القراءة بتاعة اللفة. لو مفيش منتجات مبتبعتش أي طلب، ولو المتجر رفض بتقف مع اللفة.
السجل فيه أعداد بس (الريبو عام)."""
import json, os, re, sys, time, urllib.parse
from datetime import datetime, timezone
import grocery_http as g

STORE = sorted(g.ONLY)[0]
SHARE = {"spinneys": 6}.get(STORE, 3)      # طلب للمراقبة مقابل ~٣ للفة العادية (سبينيس بطيء: مقابل ~٦)
SYNC = 45


def one(items):
    return next(iter(items), None)


def _row(price, was, stock):
    return {"price": round(float(price), 2), "list": round(float(was), 2) if was and float(was) > float(price) + 0.01 else None, "stock": bool(stock)}


def spinneys(batch):
    pid, url = batch[0]
    h = g.get("https://spinneys-egypt.com/ar/" + url.rstrip("/").split("/")[-1])
    if h is None:
        return None
    x = one(y for y in map(g._spin_item, g._nuxt_items(h)) if y and y["pid"] == pid)
    return {pid: _row(x["price"], x["list_price"], x["in_stock"])} if x else {}


def talabat(batch):
    pid, url = batch[0]
    h = g.get(url)
    if h is None:
        return None
    x = one(y for y in g._tal_items(h) if str(y["sku"]) == pid and float(y.get("price") or 0) > 0)
    return {pid: _row(x["price"], x.get("originalPrice"), x.get("inStock") is not False)} if x else {}


def noon_minutes(batch):
    pid, url = batch[0]
    h = g.get(url)
    if h is None:
        return None
    for d in g.ld_blocks(h):
        off = d.get("offers") or {}
        off = off[0] if isinstance(off, list) and off else off
        if d.get("@type") != "Product" or str(d.get("sku")) != pid or not off.get("price"):
            continue
        num = lambda v: float(str(v).replace(",", ""))
        try:
            was = num((off.get("priceSpecification") or {}).get("price"))
        except Exception:
            was = None
        i = h.find('image_key:"pzsku/' + pid.rsplit("-", 1)[0]); j = h.find("isBuyable:", i) if i > -1 else -1
        stock = h[j + 10:j + 12] == "!0" if 0 <= j - i < 1500 and j > -1 else "OutOfStock" not in str(off.get("availability"))
        return {pid: _row(num(off["price"]), was, stock)}
    return {}


def hyperone(batch):
    q = (g.HO_Q % 1).replace("filter:{}", "filter:{sku:{in:%s}}" % json.dumps([p for p, _ in batch]))
    h = g.get("https://www.hyperone.com.eg/graphql?query=" + urllib.parse.quote(q))
    if h is None:
        return None
    try:
        its = json.loads(h)["data"]["products"]["items"]
    except Exception:
        return None
    out = {}
    for it in its or []:
        mp = ((it.get("price_range") or {}).get("minimum_price") or {})
        p = float((mp.get("final_price") or {}).get("value") or 0)
        if p > 0:
            out[str(it.get("sku"))] = _row(p, (mp.get("regular_price") or {}).get("value"), it.get("stock_status") == "IN_STOCK")
    return out


ASK = {"spinneys": (spinneys, 1), "talabat": (talabat, 1), "noon_minutes": (noon_minutes, 1), "hyperone": (hyperone, 50)}


def rpc(fn, **a):
    req = g.urllib.request.Request(f"{g.SUPABASE_URL}/rest/v1/rpc/{fn}", data=json.dumps({"token": g.TOKEN, **a}).encode(),
                                   headers={"apikey": g.SUPABASE_KEY, "Authorization": "Bearer " + g.SUPABASE_KEY, "Content-Type": "application/json"})
    return json.loads(g.gone.read(req, 25) or "null")


def poke():
    try:
        g.urllib.request.urlopen(g.urllib.request.Request("https://web-production-078c1.up.railway.app/bfw/poke", data=b"", method="POST"), timeout=6).read()
    except Exception as e:
        print("poke", type(e).__name__, flush=True)


class Watch:
    def __init__(self):
        self.ver, self.batches, self.known, self.miss = "", [], {}, {}
        self.synced, self.cycle, self.changes, self.rows, self.seen = 0, 0, [], [], {}

    def sync(self, force=False):
        if not force and time.time() - self.synced < SYNC:
            return
        self.synced = time.time()
        try:
            r = rpc("fast_watch_sync", p_store=STORE, ver=self.ver, info={"cycle": round(self.cycle), "n": len(self.known), "rest": max(0, round(g.blocked_until() - time.time()))})
        except Exception as e:
            print("sync", type(e).__name__, flush=True); return
        if "items" in r:
            old, size = self.known, ASK[STORE][1]
            self.known = {p: old.get(p) or (price, stock) for p, _, price, stock in r["items"]}
            its = sorted((p, u) for p, u, _, _ in r["items"])
            self.batches = [its[i:i + size] for i in range(0, len(its), size)]
            self.miss = {k: v for k, v in self.miss.items() if k in self.known}
            print("== fast", STORE, "products", len(self.known), flush=True)
        self.ver = r["ver"]

    def check(self, batch):
        got = ASK[STORE][0](batch)
        if got is None and g.CODE not in (404, 410):
            return            # الموقع مردش: منحكمش على حاجة
        at = datetime.now(timezone.utc).isoformat(); got = got or {}
        for pid, _ in batch:
            if pid not in self.known:
                continue
            (op, os_), x = self.known[pid], got.get(pid)
            if x:
                self.miss.pop(pid, None); now = (x["price"], x["stock"]); self.seen[pid] = int(time.time())
            else:             # صفحته اختفت ٣ مرات ورا بعض = مش متوفر
                self.miss[pid] = self.miss.get(pid, 0) + 1
                if self.miss[pid] < 3:
                    continue
                now, x = (op, False), {"price": op, "list": None, "stock": False}
            if now != (op, os_):
                self.known[pid] = now
                self.changes.append({"sku": f"{STORE}:{pid}", "price": now[0], "stock": now[1], "at": at})
                self.rows.append({"store": STORE, "pid": pid, "price": x["price"], "list_price": x["list"], "in_stock": x["stock"],
                                  "discount_pct": round((1 - x["price"] / x["list"]) * 100) if x["list"] else None})
        self.flush()

    def flush(self):
        if self.changes:
            try:
                n = rpc("bf_watch_report", items=self.changes); self.changes = []
                if n:
                    print("== fast", STORE, "changes", n, flush=True); poke()
            except Exception as e:
                print("report", type(e).__name__, flush=True)
        if self.rows and not self.changes:      # السعر الجديد يظهر في التطبيق والموقع كمان
            try:
                rpc("ingest_products", items=self.rows); self.rows = []
            except Exception as e:
                print("ingest", type(e).__name__, flush=True)

    def lap_done(self, secs):
        self.cycle = secs
        if STORE in ("spinneys", "talabat") and self.seen:      # «اتراجع من كام دقيقة» لمنتجاتهم
            try:
                rpc("mark_items", p_store=STORE, items=self.seen); self.seen = {}
            except Exception as e:
                print("mark", type(e).__name__, flush=True)


def main(seconds):
    w, end, i, t0, off, asked = Watch(), time.time() + seconds, 0, time.time(), False, 0
    while time.time() < end:
        if time.time() - asked > 300:
            asked, off = time.time(), g.stopped(STORE)      # موقوف من لوحة التحكم
        w.sync(); w.flush()
        if off or not w.batches or time.time() < g.blocked_until():
            i, t0 = 0, time.time(); time.sleep(5); continue
        if i >= len(w.batches):
            w.lap_done(time.time() - t0); i, t0 = 0, time.time()
        t = time.time()
        try:
            w.check(w.batches[i])
        except g.Blocked as e:
            print("== fast", STORE, "blocked", str(e)[:3], flush=True); w.sync(True); continue
        except Exception as e:
            print("check", type(e).__name__, flush=True)
        i += 1
        time.sleep(SHARE * g.GAP + 1.5)


if __name__ == "__main__":
    main(int(sys.argv[1]))
