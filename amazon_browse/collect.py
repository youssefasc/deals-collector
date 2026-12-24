"""جامع Amazon.eg الهادي المستمر — منطق 561970e (أقسام × شرايح سعر × صفحات، كل المنتجات مش العروض بس).

- المتصفح بهويته الحقيقية، طلب واحد في المرة كل ~١٥ ثانية.
- بيقرا robots.txt الأول وبيلتزم بيه.
- أول رفض (403/429/503/كابتشا) = وقوف فوراً وتسجيل. يوم راحة، ولو اترفض تاني بيقف لحد ما حد يراجعه.
- الحفظ في جداول منفصلة (api_*) عن طريق السيرفر. ملوش علاقة بالموقع ولا بالبوت.
"""
import asyncio, os, random, re, time
import httpx
from playwright.async_api import async_playwright

API = os.environ.get("API", "https://orood-eg.vercel.app/api/amazon-api")
DELAY = float(os.environ.get("DELAY", "13"))
MINUTES = float(os.environ.get("MINUTES", "325"))
SITE = "https://www.amazon.eg"
TAG = "3rodmattfwt4-21"
MAX_PAGES = 20
BANDS = [(1, 100), (100, 250), (250, 500), (500, 1000), (1000, 2500), (2500, 5000), (5000, 15000), (15000, 200000)]
AR = str.maketrans("٠١٢٣٤٥٦٧٨٩٫٬", "0123456789.,")
COUPON = re.compile(r"(?:وفّ?ر|Save)\s*([\d.,]+\s*(?:%|٪|جنيه|EGP)?|EGP\s*[\d.,]+)\s*(?:مع|بال|ب)?\s*(?:كوبون|الكوبون|with coupon|coupon)", re.I)
BOOK = re.compile(r"غلاف ورقي|غلاف مقوى|غلاف عادي|غلاف لين|Paperback|Hardcover|Kindle|كيندل|ISBN", re.I)

READ = """async (u) => {
  try {
    const r = await fetch(u, {credentials: 'include'});
    if (!r.ok) return {err: r.status};
    const d = new DOMParser().parseFromString(await r.text(), 'text/html');
    const t = (e, s) => e.querySelector(s)?.textContent || null;
    const items = [...d.querySelectorAll('[data-component-type="s-search-result"][data-asin]')]
      .filter(e => e.dataset.asin && !e.querySelector('.puis-sponsored-label-text'))
      .map(e => ({asin: e.dataset.asin,
        title: (e.querySelector('h2')?.getAttribute('aria-label') || t(e, 'h2') || '').trim(),
        price: t(e, '.a-price:not(.a-text-price) .a-offscreen'), list: t(e, '.a-price.a-text-price[data-a-strike="true"] .a-offscreen'),
        stars: t(e, '.a-icon-star-small .a-icon-alt, .a-icon-star-mini .a-icon-alt, .a-icon-star .a-icon-alt'),
        reviews: t(e, 'a[href*="customerReviews"] .s-underline-text, a[href*="customerReviews"] span[aria-hidden="true"], a[href*="customerReviews"] .a-size-small, a[href*="customerReviews"] .a-size-mini'),
        img: e.querySelector('img.s-image')?.getAttribute('src') || null,
        oos: /غير متوفر|Currently unavailable/i.test(e.textContent), txt: (e.textContent || '').replace(/\\s+/g, ' ').slice(0, 900)}));
    return {items, blocked: /captcha|عذر/i.test(d.title || '') || !!d.querySelector('form[action*="validateCaptcha"]'),
      next: !!d.querySelector('.s-pagination-next:not(.s-pagination-disabled)')};
  } catch (e) { return {err: String(e)}; }
}"""


def log(*a): print(time.strftime("%H:%M:%S"), *a, flush=True)


def num(s):
    s = re.sub(r"[^\d.,]", "", (s or "").translate(AR)).replace(",", "").strip(".")
    try: return float(s) if s else None
    except ValueError: return None


def count(s):
    s = (s or "").translate(AR); n = num(re.sub(r"[()]", "", s))
    return None if n is None else int(round(n * (1000 if re.search(r"ألف|آلاف|K", s, re.I) else 1)))


def item(x):
    a, txt = (x["asin"] or "").upper(), (x["txt"] or "").translate(AR)
    if BOOK.search(txt) or re.fullmatch(r"\d{9}[\dX]", a): return None      # كتب ممنوعة
    price, lst = num(x["price"]), num(x["list"])
    if not price and not x["oos"]: return None
    lst = lst if price and lst and lst > price else None
    star = re.search(r"\d(?:\.\d)?", (x["stars"] or "").translate(AR)); c = COUPON.search(txt)
    return {"asin": a, "title": x["title"][:300], "brand": None, "url": f"{SITE}/dp/{a}?tag={TAG}",
            "image": re.sub(r"\._[^/]*_\.", "._AC_SL500_.", x["img"]) if x["img"] else None,
            "price": price, "list_price": lst, "discount_pct": round((1 - price / lst) * 100) if lst else None,
            "rating": float(star.group()) if star else None, "reviews": count(x["reviews"]),
            "in_stock": 0 if x["oos"] else 1, "availability": "OUT_OF_STOCK" if x["oos"] else "IN_STOCK", "coupon": c.group(1).strip() if c else None}


def allowed(robots, path):
    """قواعد robots.txt لمجموعة * (أطول قاعدة مطابقة بتكسب، ومع التعادل السماح)."""
    rules, group, open_ = [], [], False
    for ln in robots.splitlines():
        k, _, v = ln.split("#")[0].partition(":"); k, v = k.strip().lower(), v.strip()
        if k == "user-agent":
            if not open_: group = []
            group.append(v); open_ = True
        elif k in ("allow", "disallow"):
            open_ = False
            if "*" in group and v: rules.append((len(v), k == "allow", v))
    hit = [(n, ok) for n, ok, v in rules if re.match(re.escape(v).replace(r"\*", ".*").replace(r"\$", "$"), path)]
    return max(hit)[1] if hit else True


class Refused(Exception): pass


class Server:
    def __init__(self): self.c, self.t = httpx.AsyncClient(timeout=40), ("", 0)
    async def token(self):
        if os.environ.get("TEST_TOKEN"): return os.environ["TEST_TOKEN"]
        if time.time() - self.t[1] > 200:
            r = await self.c.get(os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"] + "&audience=orood-amazon", headers={"Authorization": "bearer " + os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]})
            self.t = (r.json()["value"], time.time())
        return self.t[0]
    async def post(self, body):
        for n in range(4):
            try:
                r = await self.c.post(API + "?mode=browse", json=body, headers={"Authorization": "Bearer " + await self.token()})
                if r.status_code == 200: return r.json()
                log("server", r.status_code, r.text[:150])
            except Exception as e: log("server", repr(e)[:120])
            await asyncio.sleep(10 * (n + 1))
        raise RuntimeError("storage unavailable")


# أقسام الصف الأول بترجع فاضية بشكل رابط وتشتغل بشكل تاني — بنجرب بالترتيب ونفتكر اللي نفع لكل قسم
ALIAS = {"18020637031": "grocery", "18018103031": "electronics", "18020638031": "grocery", "18021876031": "hpc", "18017989031": "beauty", "18021934031": "kitchen",
         "18018166031": "fashion", "18022561031": "videogames", "18017932031": "baby", "18022504031": "toys", "18022447031": "sporting", "18021991031": "tools",
         "18022276031": "office-products", "18017875031": "automotive", "18022333031": "pets", "18019024031": "garden", "18017808031": "arts-crafts",
         "18022048031": "industrial", "18022219031": "mi"}


def forms(node):
    a = ALIAS.get(node)
    return ["/s?rh=n%3A{n}%2C{pr}&fs=true", "/s?rh=n%3A{n}%2C{pr}"] + ([f"/s?i={a}&rh=n%3A{{n}}%2C{{pr}}", f"/s?i={a}&rh={{pr}}"] if a else [])


def url_of(depts, c, k=0):
    (lo, hi), node = BANDS[c["b"]], depts[c["d"]][0]
    return forms(node)[k].format(n=node, pr=f"p_36%3A{lo * 100}-{hi * 100}") + f"&language=ar_AE&page={c['p']}"


def advance(depts, c, more):
    """شريحة السعر الواحدة بتلف على كل الأقسام، وبعدين الشريحة اللي بعدها (تنوع من أول لفة)."""
    if more and c["p"] < MAX_PAGES: return {**c, "p": c["p"] + 1}
    if c["d"] + 1 < len(depts): return {**c, "d": c["d"] + 1, "p": 1}
    b = c["b"] + 1
    return {"v": 2, "d": 0, "b": b % len(BANDS), "p": 1, **({"lap": 1} if b >= len(BANDS) else {})}


async def main():
    sv, end = Server(), time.time() + MINUTES * 60
    st = {"depts": [["18021934031", "home"]], "cur": {"v": 2, "d": 0, "b": 1, "p": 1}}  # تجربة من غير تخزين
    if st.get("paused") or st.get("waiting_sec"):
        return log("واقف من غير أي طلب لأمازون:", {k: st.get(k) for k in ("paused", "waiting_sec", "refusals", "reason")})
    depts, cur, form, good = st["depts"], st["cur"], {}, set()
    if cur.get("v") != 2: cur = {"v": 2, "d": 6, "b": 1, "p": 1}      # ترتيب جديد: نبدأ بالأقسام اللي لسه متلمتش
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        page = await (await b.new_context(locale="ar-EG")).new_page()
        await page.route(re.compile(r".*\.(png|jpe?g|gif|webp|svg|woff2?|ttf|mp4)(\?.*)?$"), lambda r: r.abort())
        n = got = errs = 0
        try:
            r = await page.goto(SITE + "/", wait_until="domcontentloaded", timeout=45000)
            log("identity:", await page.evaluate("navigator.userAgent"), "| home", r.status)
            if r.status >= 400: raise Refused(f"home {r.status}")
            await asyncio.sleep(3)
            rb = await page.evaluate("async () => { const r = await fetch('/robots.txt'); return {s: r.status, t: await r.text()}; }")
            if rb["s"] != 200: raise Refused(f"robots {rb['s']}")
            if not allowed(rb["t"], url_of(depts, cur)):
                await sv.post({"refused": "robots.txt"}); return log("robots.txt بيمنع صفحات البحث دي — وقفت")
            D = "p_n_deal_type%3A26901036031"
            log("PROBE ALIASES", await page.evaluate("[...document.querySelectorAll('#searchDropdownBox option')].map(o => o.value.replace('search-alias=','') + '=' + o.textContent.trim()).join(' | ')"))
            P = {"deal home": f"/s?i=home&rh={D}", "deal fashion": f"/s?i=fashion&rh={D}", "deal beauty p2": f"/s?i=beauty&rh={D}&page=2",
                 "deal+price": f"/s?i=beauty&rh={D}%2Cp_36%3A25000-50000", "deal beauty sort": f"/s?i=beauty&rh={D}&s=exact-aware-popularity-rank",
                 "deal beauty reviews": f"/s?i=beauty&rh={D}&s=review-rank", "deal toys": f"/s?i=toys&rh={D}"}
            for name, u in P.items():
                u += "&language=ar_AE" + ("" if "page=" in u else "&page=1")
                if not allowed(rb["t"], u): log("PROBE", name, "robots no"); continue
                await asyncio.sleep(14)
                res = await page.evaluate(READ, SITE + u)
                if res.get("blocked") or res.get("err") in (403, 429, 503): raise Refused(str(res.get("err")))
                it = [x for x in map(item, res.get("items") or []) if x]
                log("PROBE", name, res.get("err"), len(it), "disc", sum(1 for x in it if x["discount_pct"]), "ge10", sum(1 for x in it if (x["discount_pct"] or 0) >= 10), "next", res.get("next"), "T", [x["title"][:28] for x in it[:4]], "rev", sorted([x["reviews"] or 0 for x in it])[-5:])
            u = "/s?i=fashion&rh=p_36%3A10000-25000&language=ar_AE&page=1"
            await asyncio.sleep(14)
            h = await page.evaluate("""async u => { const d = new DOMParser().parseFromString(await (await fetch(u)).text(), 'text/html');
              return [...d.querySelectorAll('[data-component-type="s-search-result"][data-asin]')].slice(0, 6).map(e => ({h2: [...e.querySelectorAll('h2')].map(h => [h.getAttribute('aria-label'), h.textContent.trim().slice(0, 90)]), alt: e.querySelector('img.s-image')?.alt?.slice(0, 120)})); }""", SITE + u)
            for x in h: log("TITLE", x)
            await b.close(); return
            log("robots.txt: مسموح")
            while time.time() < end:
                k = form.get(cur["d"], 0)
                u = url_of(depts, cur, k)
                if not allowed(rb["t"], u):
                    if cur["d"] not in good and k + 1 < len(forms(depts[cur["d"]][0])): form[cur["d"]] = k + 1; continue
                    log("robots.txt بيمنع", u); cur = {x: y for x, y in advance(depts, cur, False).items() if x != "lap"}; continue
                res = await page.evaluate(READ, SITE + u); n += 1
                if res.get("blocked"): raise Refused("captcha")
                if res.get("err") in (403, 429, 503): raise Refused(f"search {res['err']}")
                if res.get("err"):
                    errs += 1; log("page error", str(res["err"])[:100])
                    if errs >= 3: break
                    await asyncio.sleep(60); continue
                errs = 0
                if not res["items"] and cur["p"] == 1 and cur["d"] not in good:
                    if k + 1 < len(forms(depts[cur["d"]][0])):      # جرب شكل الرابط اللي بعده
                        form[cur["d"]] = k + 1; await asyncio.sleep(DELAY + random.uniform(0, 4)); continue
                    log("قسم فاضي بكل الأشكال", depts[cur["d"]]); form.pop(cur["d"], None)
                elif res["items"] and cur["d"] not in good:
                    good.add(cur["d"]); log("قسم", cur["d"] + 1, depts[cur["d"]][1], "شكل", k + 1, "منتجات", len(res["items"]))
                items = [i for i in map(item, res["items"]) if i]; got += len(items)
                nxt = advance(depts, cur, res["next"])
                o = await sv.post({"items": items, "cat": depts[cur["d"]][1], "cur": nxt})
                if n == 1 or n % 20 == 0:
                    log(f"{n} طلب، {got} قراية | قسم {cur['d'] + 1}/{len(depts)} شريحة {cur['b'] + 1} صفحة {cur['p']} | تقييم {sum(1 for i in items if i['rating'])}/{len(items)} خصم {sum(1 for i in items if i['discount_pct'])} | {o}")
                cur = {x: nxt[x] for x in ("v", "d", "b", "p")}
                await asyncio.sleep(DELAY + random.uniform(0, 4))
        except Refused as e:
            log("أمازون رفضت:", e, "— وقفت فوراً"); log("REFUSED-PROBE")
        log(f"خلصت: {n} طلب، {got} قراية منتج"); await b.close()


if __name__ == "__main__": asyncio.run(main())
