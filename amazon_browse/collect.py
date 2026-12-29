"""جامع Amazon.eg الهادي المستمر — منطق 561970e (أقسام × شرايح سعر × صفحات).

- ٣ من كل ٤ طلبات للعروض (فلتر الخصومات بتاع أمازون) والرابع لباقي المنتجات، وكل قسم بياخد ٣ صفحات وبعدين اللي بعده.

- المتصفح بهويته الحقيقية، طلب واحد في المرة كل ~٢٥ ثانية.
- بيقرا robots.txt الأول وبيلتزم بيه.
- أول رفض (403/429/503/كابتشا) = وقوف فوراً وتسجيل. يوم راحة، ولو اترفض تاني بيقف لحد ما حد يراجعه.
- الحفظ في جداول منفصلة (api_*) عن طريق السيرفر. ملوش علاقة بالموقع ولا بالبوت.
"""
import asyncio, os, random, re, time
from urllib.parse import quote
import httpx
from playwright.async_api import async_playwright

API = os.environ.get("API", "https://orood-eg.vercel.app/api/amazon-api")
DELAY = float(os.environ.get("DELAY", "23"))
MINUTES = float(os.environ.get("MINUTES", "325"))
SITE = "https://www.amazon.eg"
TAG = "3rodmattfwt4-21"
MAX_PAGES = 20
BANDS = [(1, 100), (100, 250), (250, 500), (500, 1000), (1000, 2500), (2500, 5000), (5000, 15000), (15000, 200000)]
AR = str.maketrans("٠١٢٣٤٥٦٧٨٩٫٬", "0123456789.,")
COUPON = re.compile(r"(?:وفّ?ر|Save)\s*([\d.,]+\s*(?:%|٪|جنيه|EGP)?|EGP\s*[\d.,]+)\s*(?:مع|بال|ب)?\s*(?:كوبون|الكوبون|with coupon|coupon)", re.I)
# "تم شراء أكثر من X خلال الشهر الماضي": أصدق دليل إن الناس بتشتري المنتج فعلاً
MONTH = re.compile(r"[^|]{0,70}(?:الشهر الماضي|past month)", re.I)
PROMO = [re.compile(x, re.I) for x in (r"وف[ّ]?ر[يى]?.{0,50}?عند\s*شراء.{0,25}", r"احصل\s*(?:على|علي)\s*\d+.{0,20}?بسعر\s*(?:\d+|قطعة\s*واحدة|واحدة)",
         r"عند\s*شراء.{0,4}\d+.{0,30}?احصل\s*(?:على|علي)\s*خصم.{0,10}", r"خصم\s*(?:إضافي|اضافي)\s*\d+%", r"اشتر[يى]?\s*\d+.{0,15}?احصل\s*(?:على|علي)\s*\d+.{0,20}",
         r"buy\s*\d+[,\s]*get\s*\d+.{0,15}", r"buy\s*\d+\s*for\s*the\s*price\s*of\s*\d+", r"extra\s*\d+%\s*off", r"save\s*(?:egp\s*)?[\d,]+.{0,20}?(?:spend|on any|when you buy).{0,20}")]


def bought(txt):
    m = MONTH.search(txt)
    if not m: return 0
    xs = re.findall(r"(\d[\d,.]*)\s*(ألف|آلاف|الف|K\b)?", re.split(r"تم\s*شراء|تم\s*الشراء|اشتر", m.group(0))[-1] if re.search(r"تم\s*(?:ال)?شراء|اشتر", m.group(0)) else m.group(0), re.I)
    if not xs: return 0
    n, k = xs[-1]; n = num(n) or 0
    return min(100000, int(n * (1000 if k else 1)))


def around(txt, m, a=70, b=90): return txt[max(0, m.start() - a):m.end() + b].strip()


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
        title: (([...e.querySelectorAll('h2')].pop()?.getAttribute('aria-label') || [...e.querySelectorAll('h2')].pop()?.textContent || '').trim()).replace(/^(الإعلان المدعوم|Sponsored Ad)\\s*[-–]\\s*/, ''),
        brand: e.querySelectorAll('h2').length > 1 ? t(e, 'h2').trim().slice(0, 60) : null,
        price: t(e, '.a-price:not(.a-text-price) .a-offscreen'), list: t(e, '.a-price.a-text-price[data-a-strike="true"] .a-offscreen'),
        stars: t(e, '.a-icon-star-small .a-icon-alt, .a-icon-star-mini .a-icon-alt, .a-icon-star .a-icon-alt'),
        reviews: t(e, 'a[href*="customerReviews"] .s-underline-text, a[href*="customerReviews"] span[aria-hidden="true"], a[href*="customerReviews"] .a-size-small, a[href*="customerReviews"] .a-size-mini'),
        img: e.querySelector('img.s-image')?.getAttribute('src') || null,
        oos: /غير متوفر|Currently unavailable/i.test(e.textContent), txt: (e.textContent || '').replace(/\\s+/g, ' ').slice(0, 1600)}));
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
    word = re.search(r"كوبون|قسيمة|coupon", txt, re.I); pr = next((m for m in (x.search(txt) for x in PROMO) if m), None)
    return {"asin": a, "title": x["title"][:300], "brand": x.get("brand"), "url": f"{SITE}/dp/{a}?tag={TAG}",
            "image": re.sub(r"\._[^/]*_\.", "._AC_SL500_.", x["img"]) if x["img"] else None,
            "price": price, "list_price": lst, "discount_pct": round((1 - price / lst) * 100) if lst else None,
            "rating": float(star.group()) if star else None, "reviews": count(x["reviews"]),
            "in_stock": 0 if x["oos"] else 1, "availability": "OUT_OF_STOCK" if x["oos"] else "IN_STOCK", "coupon": c.group(1).strip() if c else None,
            "bought": bought(txt), "promo": re.sub(r"\s+", " ", pr.group(0)).strip()[:90] if pr else None, "ctext": around(txt, word) if word else None}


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


DEAL = "p_n_deal_type%3A26901036031"
# (المفتاح، القسم عندنا، أسماء القسم المحتملة) — رقم = قسم بالرقم، والاسم الغلط أمازون بترجعله "كل العروض" فبنكشفه ونتخطاه
SOURCES = [("phones", "phones", ["21832868031"]), ("grocery", "grocery", ["grocery"]), ("beauty", "beauty", ["beauty"]), ("home", "home", ["home"]),
           ("fashion", "fashion", ["fashion", "apparel", "clothing"]), ("hpc", "health", ["hpc"]), ("toys", "kids", ["toys"]), ("computers", "computers", ["21832872031"]),
           ("baby", "kids", ["baby", "baby-products"]), ("sporting", "sports", ["sporting", "sporting-goods", "k:ادوات رياضية"]), ("audio", "audio", ["21832869031"]),
           ("tools", "home", ["tools", "hi", "home-improvement"]), ("games", "gaming", ["videogames", "video-games"]), ("kitchen", "home", ["kitchen", "k:اجهزة مطبخ كهربائية"]),
           ("watch", "smartwatches", ["21832878031"]), ("office", "books_office", ["office-products", "stationery"]), ("auto", "auto", ["automotive"]),
           ("pets", "other", ["pets", "pet-supplies"]), ("tvs", "tvs_node", ["21832881031"]), ("garden", "home", ["garden", "lawn-garden"]),
           ("electronics", "electronics", ["electronics"]), ("shoes", "fashion", ["shoes", "k:كوتشي"]), ("luggage", "fashion", ["luggage", "k:شنطة سفر"]), ("crafts", "other", ["arts-crafts"]),
           ("industrial", "other", ["industrial"]), ("mi", "other", ["mi"]), ("grocery2", "grocery", ["18020637031"]),
           # أجهزة حقيقية بالاسم جوه عروض أمازون (٢٠ صفحة لكل كلمة، في دور العروض بس)
           ("w_airfryer", "appliances", ["k:قلاية هوائية"]), ("w_blender", "appliances", ["k:خلاط"]), ("w_vacuum", "appliances", ["k:مكنسة كهربائية"]),
           ("w_washer", "appliances", ["k:غسالة ملابس"]), ("w_fridge", "appliances", ["k:ثلاجة"]), ("w_heater", "appliances", ["k:دفاية"]),
           ("w_coffee", "appliances", ["k:ماكينة قهوة"]), ("w_iron", "appliances", ["k:مكواة"]), ("w_micro", "appliances", ["k:ميكروويف"]),
           ("w_phone", "phones", ["k:موبايل اندرويد"]), ("w_tv", "tvs_node", ["k:تلفزيون سمارت"]), ("w_laptop", "computers", ["k:لابتوب"]), ("w_tablet", "computers", ["k:تابلت"])]
TURN = 3            # صفحات لكل قسم في الدور
ALL = f"/s?rh={DEAL}&language=ar_AE&page=1"


def url_of(name, deal, b, page):
    """b=0 الأشهر من غير سعر، و1..8 شرايح السعر."""
    rh = ([f"n%3A{name}"] if name.isdigit() else []) + ([DEAL] if deal else [])
    head = f"k={quote(name[2:])}&" if name.startswith("k:") else "" if name.isdigit() else f"i={name}&"
    if b: rh.append(f"p_36%3A{BANDS[b - 1][0] * 100}-{BANDS[b - 1][1] * 100}")
    return "/s?" + head + "rh=" + "%2C".join(rh) + ("&fs=true" if name.isdigit() else "") + f"&language=ar_AE&page={page}"


def word(i): return SOURCES[i][2][-1].startswith("k:") and (SOURCES[i][0].startswith("w_"))


class Lane:
    """مؤشر لكل قسم: [شريحة، صفحة، لفات]. بياخد TURN صفحات من القسم وبعدين ينقل على اللي بعده."""
    def __init__(self, st, deal):
        self.deal, self.i, self.t, self.pos = deal, st.get("i", 0) % len(SOURCES), st.get("t", 0), dict(st.get("pos") or {})
    def dump(self): return {"i": self.i, "t": self.t, "pos": self.pos}
    def here(self):
        k = SOURCES[self.i][0]; return self.pos.setdefault(k, [0 if self.deal else 1, 1, 0])
    def skip(self): self.i, self.t = (self.i + 1) % len(SOURCES), 0
    def step(self, more):
        p = self.here()
        if more and p[1] < MAX_PAGES: p[1] += 1
        elif p[0] < len(BANDS) and not word(self.i): p[0], p[1] = p[0] + 1, 1
        else: p[0], p[1], p[2] = (0 if self.deal else 1), 1, p[2] + 1
        self.t += 1
        if self.t >= TURN: self.skip()


async def main():
    sv, end = Server(), time.time() + MINUTES * 60
    st = await sv.post({"hello": 1, "v": 3, "resume": os.environ.get("RESUME") == "true"})
    w = st.get("waiting_sec") or 0
    if w and not st.get("paused") and w < MINUTES * 60 - 1800:      # الراحة هتخلص جوه الوردية: نستنى من غير أي طلب لأمازون، وبعدها نبدأ (جدول جيت هاب بيتأخر ساعات)
        log("راحة", w // 60, "دقيقة من غير أي طلب لأمازون"); await asyncio.sleep(w + 5)
        st = await sv.post({"hello": 1, "v": 3})
    if st.get("paused") or st.get("waiting_sec"):
        return log("واقف من غير أي طلب لأمازون:", {k: st.get(k) for k in ("paused", "waiting_sec", "refusals", "reason")})
    c = st["cur"] if st["cur"].get("v") == 3 else {}
    deals, rest, turn = Lane(c.get("deals") or {}, True), Lane(c.get("rest") or {}, False), c.get("n", 0)
    names, tryi = {}, {}          # الاسم الشغال لكل قسم في الوردية دي (None = مفيش)
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        page = await (await b.new_context(locale="ar-EG")).new_page()
        await page.route(re.compile(r".*\.(png|jpe?g|gif|webp|svg|woff2?|ttf|mp4)(\?.*)?$"), lambda r: r.abort())
        n = got = disc = errs = 0
        try:
            r = await page.goto(SITE + "/", wait_until="domcontentloaded", timeout=45000)
            log("identity:", await page.evaluate("navigator.userAgent"), "| home", r.status)
            if r.status >= 400: raise Refused(f"home {r.status}")
            await asyncio.sleep(3)
            rb = await page.evaluate("async () => { const r = await fetch('/robots.txt'); return {s: r.status, t: await r.text()}; }")
            if rb["s"] != 200: raise Refused(f"robots {rb['s']}")
            if not allowed(rb["t"], ALL):
                await sv.post({"refused": "robots.txt"}); return log("robots.txt بيمنع صفحات البحث دي — وقفت")
            log("robots.txt: مسموح")

            async def read(u):
                nonlocal n, errs
                while True:
                    res = await page.evaluate(READ, SITE + u); n += 1
                    if res.get("blocked"): raise Refused("captcha")
                    if res.get("err") in (403, 429, 503): raise Refused(f"search {res['err']}")
                    await asyncio.sleep(DELAY + random.uniform(0, 4))
                    if not res.get("err"): errs = 0; return res
                    errs += 1; log("page error", str(res["err"])[:100])
                    if errs >= 3: raise RuntimeError("page errors")
                    await asyncio.sleep(60)

            mixed = {x["asin"] for x in (await read(ALL))["items"]}      # صفحة "كل العروض" للمقارنة
            while time.time() < end:
                if all(names.get(k[0], 1) is None for k in SOURCES): log("مفيش ولا قسم شغال"); break
                lane = rest if turn % 4 == 3 else deals
                if lane is rest and word(lane.i): lane.skip(); continue
                key, cat, cands = SOURCES[lane.i]
                if key in names and names[key] is None: lane.skip(); continue
                if key not in names:                    # أول مرة في الوردية: نتأكد إن اسم القسم صح
                    k = tryi.get(key, 0); u = url_of(cands[k], True, 0, 1)
                    asins = {x["asin"] for x in (await read(u))["items"]} if allowed(rb["t"], u) else set()
                    same = len(asins & mixed) / len(asins) if asins else 1
                    if asins and same < 0.7: names[key] = cands[k]; log("قسم شغال:", key, cands[k], len(asins), f"تشابه {same:.0%}")
                    elif k + 1 < len(cands): tryi[key] = k + 1
                    else: names[key] = None; log("قسم ملوش اسم شغال:", key, cands, len(asins), f"تشابه {same:.0%}")
                    continue
                pos = lane.here(); u = url_of(names[key], lane.deal, pos[0], pos[1])
                if not allowed(rb["t"], u): log("robots.txt بيمنع", u); lane.skip(); turn += 1; continue
                at = f"{'عروض' if lane.deal else 'عام'} {key} شريحة {pos[0]} صفحة {pos[1]}"
                res = await read(u)
                items = [i for i in map(item, res["items"]) if i]; got += len(items); d = sum(1 for i in items if i["discount_pct"]); disc += d
                lane.step(res["next"]); turn += 1
                o = await sv.post({"items": items, "cat": cat, "cur": {"v": 3, "n": turn % 4, "deals": deals.dump(), "rest": rest.dump()}})
                if o.get("stop"): log("وقفت لحد أول الشهر: حد الكتابة في القاعدة قرّب", o); break
                if n < 6 or n % 20 == 0:
                    raw = [x["txt"] for x in res["items"] if x["txt"]]
                    for w, rx in (("شراء", MONTH), ("كوبون", re.compile("كوبون|قسيمة|coupon", re.I)), ("عرض", re.compile("عند شراء|احصل على|اشتر[يى]? \\d", re.I))):
                        h = [around(t, m, 40, 60) for t in raw for m in [rx.search(t.translate(AR))] if m]
                        if h: log(f"عينة {w} ({len(h)} من {len(raw)}):", h[0][:170])
                if n < 6 or n % 20 == 0: log(f"{n} طلب، {got} قراية، {disc} بخصم | {at} | {len(items)} منتج {d} خصم | {o}")
        except Refused as e:
            log("أمازون رفضت:", e, "— وقفت فوراً"); log(await sv.post({"refused": str(e)}))
        except RuntimeError as e: log("وقفت:", e)
        log(f"خلصت: {n} طلب، {got} قراية منتج، {disc} بخصم"); await b.close()


if __name__ == "__main__": asyncio.run(main())
