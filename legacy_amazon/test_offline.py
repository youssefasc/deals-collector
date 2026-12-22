"""اختبار أوفلاين: دالة التنقل الأصلية (561970e) + قارئ 11 ديسمبر + القارئ الحالي على نفس الصفحات. مفيش أي طلب لأمازون."""
import asyncio, json, os, re, subprocess, sys
from urllib.parse import urlsplit, parse_qs
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, H)
os.environ.update(SEARCH_DELAY="0")
import main_561970e as m
from playwright.async_api import async_playwright
def card(n):
    lst = f'<span class="a-price a-text-price" data-a-size="b"><span class="a-offscreen">{n*2+100}.00 جنيه</span></span>' if n % 4 else ''
    ad = '<span class="puis-sponsored-label-text">ممول</span>' if n % 20 == 7 else ''
    return (f'<div data-component-type="s-search-result" data-x="1" data-asin="B0TEST{n:04d}">{ad}<h2 aria-label="منتج رقم {n}"><span>منتج رقم {n}</span></h2>'
            f'<img class="s-image" src="https://m.media-amazon.com/images/I/a{n}._AC_UL320_.jpg"><span class="a-price" data-a-size="xl"><span class="a-offscreen">{n+100}.50 جنيه</span></span>{lst}</div>')
def html(p):
    nx = 's-pagination-next' if p < 3 else 's-pagination-next s-pagination-disabled'
    b = ''.join(card(n) for n in range((p-1)*20, p*20)).replace('data-component-type="s-search-result" data-x="1" ', 'data-component-type="s-search-result" ')
    return f'<html><head><title>Amazon.eg</title></head><body>{b}<a class="s-pagination-item {nx}">x</a></body></html>'
class DB:
    rows = {}
    async def ingest(self, items):
        for i in items: self.rows[i["pid"]] = i
async def main():
    seen = []
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"]); ctx = await b.new_context(offline=False)
        async def h(r):
            q = parse_qs(urlsplit(r.request.url).query)
            if "page" in q: seen.append(int(q["page"][0]))
            await r.fulfill(status=200, content_type="text/html; charset=utf-8", body=html(int(q["page"][0])) if "page" in q else "<title>x</title>")
        await ctx.route("**/*", h)
        pg = await ctx.new_page(); await pg.goto("https://www.amazon.eg/")
        async def gate(*a): pass
        m.gate = gate; db = DB()
        try: await asyncio.wait_for(m.search_source_loop(m.Amazon(pg), db, "grocery", "grocery"), 15)
        except asyncio.TimeoutError: pass
        await b.close()
    old = {k: (v["price"], v["list_price"]) for k, v in DB.rows.items()}
    js = open(os.path.join(H, "../site/api/amazon-collect.js"), encoding="utf8").read()
    ts = open(os.path.join(H, "edge_collect_dec11.ts"), encoding="utf8").read()
    cut = lambda s, a, z: s[s.index(a):s.index(z, s.index(a))]
    now = cut(js, "const BOOK =", "const ACC")
    e = cut(ts, "function amazonCards", "function amazonNowJob")
    e = re.sub(r"\(h: string\)", "(h)", e); e = re.sub(r"const out: any\[\]", "const out", e); e = re.sub(r": number \| null", "", e)
    pages = json.dumps([html(i) for i in (1, 2, 3)], ensure_ascii=False)
    run = lambda code, fn: {k: tuple(v) for k, v in json.loads(subprocess.run(["node", "-e", code + f";const o={{}};for(const h of {pages})for(const x of {fn}(h).out)o[x.asin]=[x.price,x.list];console.log(JSON.stringify(o))"], capture_output=True, text=True, check=True).stdout).items()}
    cur = run(now, "cards"); dec = run(now.split("function cards")[0] + "const usedPrice=()=>null;" + e, "amazonCards")
    print("pages visited by 561970e:", seen[:3], "| products per version  nov:", len(old), " dec11:", len(dec), " now:", len(cur))
    print("identical prices:", old == dec == cur, "| kept today (discount only):", sum(1 for p, l in cur.values() if l and l > p))
    assert seen[:3] == [1, 2, 3] and len(old) == 57 and old == dec == cur
    print("OK")
asyncio.run(main())
