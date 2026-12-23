"""تشغيلة واحدة حقيقية لجامع 561970e على Amazon.eg.

بتستخدم دالة التنقل والقراءة الأصلية (search_source_loop) زي ما هي، والفرق:
- المتصفح بهويته الحقيقية (الأصل كان بيكتب User-Agent لويندوز).
- بتقف نهائي عند أول رفض أو كابتشا — من غير إعادة محاولة.
- الحفظ في ملفات (out/) بس: مفيش Supabase ولا Turso ولا الموقع.
"""
import asyncio, json, os, sys, time
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, H)
os.environ.setdefault("SEARCH_MAX_PAGES", "20")
os.environ.setdefault("SEARCH_DELAY", "3")
os.environ.setdefault("NODE_DELAY", "3")
import main_561970e as m
from playwright.async_api import async_playwright

OUT = os.environ.get("OUT", "out")


class Refused(Exception): pass
class LapDone(Exception): pass


class Amz(m.Amazon):
    @property
    def backoff_until(self): return 0
    @backoff_until.setter
    def backoff_until(self, v):
        if v: raise Refused("Amazon refused a search page")   # الأصل كان بيستنى ويعيد — هنا بنقف
    async def heal(self, err): raise RuntimeError(err)


class FileDB:
    def __init__(self): self.rows = {}
    async def ingest(self, items):
        for i in items: self.rows[i["pid"]] = {**i, "collected_at": time.time()}


async def main():
    os.makedirs(OUT, exist_ok=True)
    db, result, per = FileDB(), "completed", {}
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        page = await (await b.new_context(locale="ar-EG")).new_page()
        m.log("browser identity:", await page.evaluate("navigator.userAgent"))
        try:
            r = await page.goto("https://www.amazon.eg/", wait_until="domcontentloaded", timeout=45000)
            title = await page.title()
            m.log("home page: HTTP", r.status, "| title:", title[:80])
            if r.status >= 400: raise Refused(f"home page HTTP {r.status}")
            await asyncio.sleep(3)
            amz = Amz(page)
            for node, src in [(True, m.NODE_SOURCES), (False, m.SEARCH_SOURCES)]:
                for alias, cat in src:
                    laps = {"top": 0}
                    async def gate(name):
                        # gate بتتنده في أول اللفة وبعد كل صفحة؛ اللفة خلصت لما الدالة تطبع search done
                        if laps["top"]: raise LapDone
                    olog = m.log
                    def log(*a, _o=olog):
                        _o(*a)
                        if a and str(a[0]).startswith("search done"): laps["top"] = 1
                    m.gate, m.log = gate, log
                    n0 = len(db.rows)
                    try: await m.search_source_loop(amz, db, alias, cat, node=node)
                    except LapDone: pass
                    finally:
                        m.log = olog; per[f"{alias}:{cat}"] = len(db.rows) - n0
        except Refused as e: result = f"refused: {e}"
        except Exception as e: result = f"error: {e!r}"[:300]
        await b.close()
    rows = list(db.rows.values())
    rep = {"result": result, "requests": m.stats["requests"], "products": len(rows), "errors": m.stats["errors"],
           "with_discount": sum(1 for x in rows if x["discount_pct"]), "per_source": per}
    json.dump(rows, open(f"{OUT}/products.json", "w", encoding="utf8"), ensure_ascii=False, indent=1)
    json.dump(rep, open(f"{OUT}/report.json", "w", encoding="utf8"), ensure_ascii=False, indent=1)
    m.log("REPORT", json.dumps(rep, ensure_ascii=False))
    for x in rows[:10]: m.log("SAMPLE", x["pid"], x["price"], x["list_price"], x["title"][:70])


if __name__ == "__main__": asyncio.run(main())
