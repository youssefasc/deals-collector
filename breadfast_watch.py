"""مراقبة منتجات بريد فاست اللي اختارها يوسف في البوت: بيراجع رفوفهم بس، ورا بعض، طول الوردية.

بيقف في نفس طابور اللفة العادية (breadfast_collect._paced): طلب ليه وطلب ليها، فالضغط على بريد فاست زي ما هو.
لو القايمة فاضية مبيبعتش أي طلب. ولو بريد فاست رفض بيقف مع اللفة العادية نفس مدة الراحة.
"""
import json, os, sys, time, urllib.request
from datetime import datetime, timezone
import breadfast_collect as bc

BOT = "https://web-production-078c1.up.railway.app/bfw/poke"
URL, KEY, TOK = os.environ["SUPABASE_URL"], os.environ["SUPABASE_KEY"], os.environ["INGEST_TOKEN"]


def rpc(fn, **a):
    q = urllib.request.Request(f"{URL}/rest/v1/rpc/{fn}", data=json.dumps({"token": TOK, **a}).encode(),
                               headers={"apikey": KEY, "Authorization": "Bearer " + KEY, "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(q, timeout=20).read() or "null")


def poke():
    try:      # «في جديد» بس، من غير أي بيانات. البوت بيسحب التفاصيل بنفسه
        urllib.request.urlopen(urllib.request.Request(BOT, data=b"", method="POST"), timeout=6).read()
    except Exception as e:
        print("poke", type(e).__name__, flush=True)      # البوت بيسأل لوحده كل شوية كمان


def rest_until():
    t = bc.blocked_until()
    try:
        t = max(t, float(open("out/refused_at").read()) + 7200)
    except Exception:
        pass
    return t


class Watch:
    def __init__(self):
        self.ver, self.shelves, self.known, self.miss, self.synced, self.cycle, self.pending = "", {}, {}, {}, 0, 0, []

    def sync(self, force=False):
        if not force and time.time() - self.synced < 20:
            return
        self.synced = time.time()
        try:
            r = rpc("bf_watch_sync", ver=self.ver, info={"cycle": round(self.cycle), "shelves": len(self.shelves), "rest": max(0, round(rest_until() - time.time()))})
        except Exception as e:
            print("sync", type(e).__name__, flush=True); return
        if "items" in r:
            self.shelves, old = {}, self.known
            self.known = {}
            for sku, shelf, price, stock in r["items"]:
                self.shelves.setdefault(str(shelf), []).append(sku)
                self.known[sku] = old.get(sku) or (price, stock)
            self.miss = {k: v for k, v in self.miss.items() if k in self.known}
            print("== watch: products", len(self.known), "shelves", len(self.shelves), flush=True)
        self.ver = r["ver"]

    def check(self, shelf):
        raw = bc._get(f"{bc.bf.BASE}/subcategories/{shelf}", {"serve": "now", "warehouseId": bc.bf.WAREHOUSE_ID})
        if not isinstance(raw, list) or not raw:
            return
        at = datetime.now(timezone.utc).isoformat()
        tmp = bc.SHELF_CACHE % shelf
        json.dump(raw, open(tmp + ".t", "w")); os.replace(tmp + ".t", tmp)
        seen = {}
        for it in raw:
            p = bc.parse_item(it, "", "")
            if p:
                seen.setdefault(p["sku"], p)
        for sku in self.shelves.get(shelf, []):
            p, (op, os_) = seen.get(sku), self.known[sku]
            if p:
                self.miss.pop(sku, None); now = (p["price"], p["in_stock"])
            else:       # اختفى من الرف مرتين ورا بعض = مش متوفر
                self.miss[sku] = self.miss.get(sku, 0) + 1
                if self.miss[sku] < 2:
                    continue
                now = (op, False)
            if now != (op, os_):
                self.known[sku] = now
                self.pending.append({"sku": sku, "price": now[0], "stock": now[1], "at": at})
        self.flush()

    def flush(self):
        if not self.pending:
            return
        try:
            n = rpc("bf_watch_report", items=self.pending)
            self.pending = []
            if n:
                print("== watch: changes", n, flush=True); poke()
        except Exception as e:
            print("report", type(e).__name__, flush=True)      # هتتبعت مع اللي بعدها


def main(seconds):
    w, end, i, t0 = Watch(), time.time() + seconds, 0, time.time()
    while time.time() < end:
        w.sync(); w.flush()
        ids = sorted(w.shelves)
        if not ids or time.time() < rest_until():
            i, t0 = 0, time.time(); time.sleep(5); continue
        if i >= len(ids):
            w.cycle, i, t0 = time.time() - t0, 0, time.time()
        try:
            w.check(ids[i])
        except RuntimeError as e:
            print("== watch:", e, flush=True); w.sync(True); continue
        except Exception as e:
            print("check", type(e).__name__, flush=True)
        i += 1
        time.sleep(4)      # ربع الوقت للمراقبة، والباقي للفة العادية


if __name__ == "__main__":
    main(int(sys.argv[1]))
