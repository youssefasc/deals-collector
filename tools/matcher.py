"""مطابقة نفس المنتج بين المتاجر (مقارنة الأسعار).

القاعدة: لو مش متأكدين إن ده نفس المنتج بالظبط → مفيش مطابقة.
شروط إجبارية: نفس الماركة + نفس الحجم بالظبط + نفس عدد العبوات + نفس كلمات النوع (دسم/نكهة/...).
بعدها درجة تشابه للكلمات الباقية (بالعربي، والإنجليزي بيتترجم بقاموس متعلم من أسماء بريد فاست المزدوجة).
"""
import re, math, collections, unicodedata

AR_DIG = str.maketrans("٠١٢٣٤٥٦٧٨٩٫", "0123456789.")
DIAC = re.compile(r"[\u064B-\u0652\u0640]")


def norm(s):
    s = unicodedata.normalize("NFKC", s or "").translate(AR_DIG).lower()
    s = DIAC.sub("", s)
    s = re.sub("[أإآٱ]", "ا", s).replace("ة", "ه").replace("ى", "ي").replace("ؤ", "و").replace("ئ", "ي")
    s = s.replace("&", " and ").replace("’", "'").replace("`", "'")
    return s


# ───────── الحجم ─────────
UNITS = {  # → (نوع, معامل للتحويل لجرام/مل/قطعة)
    "g": ("w", 1), "gm": ("w", 1), "gr": ("w", 1), "grs": ("w", 1), "gram": ("w", 1), "grams": ("w", 1), "gms": ("w", 1),
    "جم": ("w", 1), "جرام": ("w", 1), "غرام": ("w", 1), "غ": ("w", 1), "جم.": ("w", 1), "جرامات": ("w", 1), "ج": ("w", 1),
    "kg": ("w", 1000), "k": ("w", 1000), "kgs": ("w", 1000), "كجم": ("w", 1000), "كيلو": ("w", 1000), "كغ": ("w", 1000), "كيلوجرام": ("w", 1000), "كج": ("w", 1000),
    "ml": ("v", 1), "مل": ("v", 1), "مللي": ("v", 1), "ملي": ("v", 1), "ملل": ("v", 1),
    "l": ("v", 1000), "ltr": ("v", 1000), "lt": ("v", 1000), "liter": ("v", 1000), "litre": ("v", 1000), "liters": ("v", 1000),
    "لتر": ("v", 1000), "ل": ("v", 1000), "لترات": ("v", 1000), "لتر.": ("v", 1000),
}
U_RE = "|".join(sorted(map(re.escape, UNITS), key=len, reverse=True))
SIZE_RE = re.compile(r"(?<![\w.])(\d+(?:\.\d+)?)\s*(" + U_RE + r")(?![a-z\u0621-\u064a])")
PACK_RES = [
    re.compile(r"(?:x|×|\*)\s*(\d{1,3})(?!\s*(?:" + U_RE + r")(?![a-z\u0621-\u064a]))(?:\s*(?:pcs|pieces|piece|pack|قطع|قطعه|عبوات|عبوه|اكياس|كيس))?"),
    re.compile(r"(\d{1,3})\s*(?:x|×|\*)(?=\s*\d)"),
    re.compile(r"(?<![\w.])(\d{1,3})\s*(?:pcs|pieces|pack|packs|sachets|bags|tea bags|قطع|قطعه|عبوات|اكياس|كيس|ظرف|اظرف|فتله|فتلة|بكر|لفافات|رول)(?![a-z\u0621-\u064a])"),
    re.compile(r"(?:عدد|pack of)\s*(\d{1,3})"),
]
COMBO = re.compile(r"(\d)\s*\+\s*(\d)")


def size_of(t):
    """يرجع (نوع، كمية بالجرام/المل، عدد العبوات، علامة عرض زي 5+1) أو None لو مش واضح."""
    sizes = [(UNITS[u][0], round(float(q) * UNITS[u][1], 1)) for q, u in SIZE_RE.findall(t)]
    sizes = [s for s in sizes if s[1] > 0]
    if not sizes or len({s for s in sizes}) > 1:
        return None   # مفيش حجم، أو أكتر من حجم مختلف (كومبو/غامض) → مش هنطابق
    pack = 1
    for r in PACK_RES:
        m = r.search(t)
        if m:
            pack = int(m.group(1)); break
    combo = COMBO.search(t)
    return sizes[0][0], sizes[0][1], pack, (combo.group(0).replace(" ", "") if combo else "")


def strip_size(t):
    t = SIZE_RE.sub(" ", t)
    for r in PACK_RES:
        t = r.sub(" ", t)
    return COMBO.sub(" ", t)


# ───────── الكلمات ─────────
STOP = set("""من في مع و او ب بال ال - , . ( ) عبوه عبوة كيس علبه برطمان زجاجه زجاج بلاستيك جديد new pack of the with and for in
pcs piece pieces x حجم وزن عرض offer free مجانا هديه gift size اقتصادي اقتصاديه بالوزن""".split())
SYN = {  # توحيد مرادفات عربي
    "حليب": "لبن", "جبن": "جبنه", "معكرونه": "مكرونه", "باستا": "مكرونه", "شوكولاته": "شيكولاته", "شوكولا": "شيكولاته", "شكولاته": "شيكولاته",
    "شيكولا": "شيكولاته", "شوكلت": "شيكولاته", "فانيلا": "فانيليا", "فراوله": "فراوله", "رز": "ارز", "زبدي": "زبادي", "يوغورت": "زبادي",
    "زيتون": "زيتون", "عباد": "عباد", "سمنه": "سمن", "صويا": "صويا", "طماطم": "طماطم", "كاتشب": "كاتشب", "كتشب": "كاتشب",
    "نسكافيه": "نسكافيه", "قهوه": "قهوه", "بن": "قهوه", "شاى": "شاي", "سكر": "سكر", "دقيق": "دقيق", "طحين": "دقيق",
    "مانجا": "مانجو", "منجو": "مانجو", "بالفراوله": "فراوله", "بالمانجو": "مانجو", "بالشيكولاته": "شيكولاته", "بالموز": "موز",
    "بالفانيليا": "فانيليا", "بالكراميل": "كراميل", "بالعسل": "عسل", "بالبندق": "بندق", "بالليمون": "ليمون", "بالنعناع": "نعناع",
}
# كلمات بتغيّر المنتج: لو موجودة في واحد ومش في التاني → مش نفس المنتج
CRIT_GROUPS = {
    "fat": {"كامل": "full", "full": "full", "cream": None, "خالي": "skim", "skimmed": "skim", "skim": "skim", "نصف": "half", "half": "half",
            "low": "low", "قليل": "low", "لايت": "light", "light": "light", "lite": "light", "دايت": "diet", "diet": "diet", "زيرو": "zero", "zero": "zero"},
    "free": {"لاكتوز": "lacfree", "lactose": "lacfree", "سكر": None},
}
FLAVORS = set("""فراوله مانجو شيكولاته فانيليا موز كراميل عسل بندق ليمون نعناع تفاح برتقال جوافه خوخ اناناس كوكتيل رمان توت كرز بطيخ
عنب مشمش جوز هند كيوي باشن سادة ساده طبيعي حار شطه جبنه زعتر زيتون فلفل بصل ثوم طماطم بسمتي مصري امريكي شرقي فرن بنكهه
ريحان شيا كينوا خضروات دجاج فراخ لحم لحمه بقري سمك تونه رايب شاي قهوه كاكاو كابتشينو لاتيه موكا بيستاشيو فستق لوز بلح تمر مكسرات""".split())


class Dict:
    """قاموس ماركات + ترجمة كلمات إنجليزي→عربي، متعلم من أسماء بريد فاست اللي جاية بالاتنين."""

    def __init__(self, alias_rows):
        self.brands = {}      # صيغة → id
        pairs = collections.Counter()
        for x in alias_rows:
            be, ba = norm(x.get("brand_en") or "").strip(), norm(x.get("brand_ar") or "").strip()
            if not be or be in ("breadfast", "generic", "other"):
                continue
            bid = be
            self.brands.setdefault(be, bid)
            if ba:
                self.brands.setdefault(ba, bid)
                # الماركة زي ما هي مكتوبة في أول الاسم العربي (أحيانا بتختلف حرف عن brand_ar)
                ta = norm(x.get("title") or "").split()
                n = len(ba.split())
                if len(ta) >= n:
                    first = " ".join(ta[:n])
                    if first != ba and lev(first, ba) <= 1:
                        self.brands.setdefault(first, bid)
            # ترجمة كلمات
            en = [w for w in toks(strip_size(norm(x.get("title_en") or "")), raw=True) if w not in be.split()]
            ar = [w for w in toks(strip_size(norm(x.get("title") or "")), raw=True) if w not in ba.split()]
            for e in set(en):
                for a in set(ar):
                    pairs[(e, a)] += 1
        ecount, acount = collections.Counter(), collections.Counter()
        for (e, a), c in pairs.items():
            ecount[e] += c; acount[a] += c
        best = {}
        for (e, a), c in pairs.items():
            if c < 3:
                continue
            # درجة ارتباط (Dice) — نختار أقوى كلمة عربي لكل كلمة إنجليزي
            sc = 2 * c / (ecount[e] ** .5 * acount[a] ** .5 * 2)
            if sc > best.get(e, (0, ""))[0]:
                best[e] = (sc, a)
        self.tr = {e: a for e, (sc, a) in best.items() if sc >= 0.25}
        self.tr.update(MANUAL_TR)
        self.bkeys = sorted(self.brands, key=len, reverse=True)
        sk = collections.defaultdict(set)
        for k, b in self.brands.items():
            x = skel(k.replace(" ", ""))
            if len(x) >= 4:
                sk[x].add(b)
        self.sk2b = {x: next(iter(b)) for x, b in sk.items() if len(b) == 1}

    def learn(self, titles):
        """ماركات مش موجودة في بريد فاست: كلمة (أو كلمتين) بتيجي في أول الاسم أو بعد «من» كتير، ونادرا في نص الاسم."""
        pre, anywhere = collections.Counter(), collections.Counter()
        for t in titles:
            ws = re.findall(r"[a-z\u0621-\u064a0-9']+", strip_size(norm(t)))
            if not ws:
                continue
            seen = set()
            for n in (1, 2):
                for i in range(len(ws) - n + 1):
                    seen.add(" ".join(ws[i:i + n]))
            for g in seen:
                anywhere[g] += 1
            cands = {" ".join(ws[:1]), " ".join(ws[:2])}
            if "من" in ws:
                j = ws.index("من") + 1
                cands |= {" ".join(ws[j:j + 1]), " ".join(ws[j:j + 2])}
            for c in cands:
                if c:
                    pre[c] += 1
        learned = {}
        for c, n in pre.items():
            if n < 3 or len(c) < 3 or c in self.brands or any(w in STOP or w in COMMON or w.isdigit() for w in c.split()):
                continue
            if n / anywhere[c] < 0.7:
                continue
            learned[c] = n
        # «دون» لوحدها مش ماركة لو «دون لوبيز» دايما بعدها
        for c in list(learned):
            if " " not in c and any(k.startswith(c + " ") and learned[k] >= 0.8 * learned[c] for k in learned if " " in k):
                del learned[c]
        dict_keys = set(self.brands)
        for c in list(learned):   # «الضحى معكرونة» مش ماركة جديدة — الضحى معروفة
            pad = " " + c + " "
            if any((" " + k + " ") in pad for k in dict_keys):
                del learned[c]
        self.learned = {}
        for c in learned:
            sk = skel(c.replace(" ", ""))
            if len(sk) >= 3:
                self.learned[c] = self.sk2b.get(sk, "sk:" + sk)
        self.lkeys = sorted(self.learned, key=len, reverse=True)
        return learned

    def brand(self, t):
        """الماركة في الاسم (الأطول الأول، وبعدها بالحروف الساكنة عشان اختلاف الكتابة). بنرجع (id, الاسم من غير الماركة)."""
        pad = " " + t + " "
        for k in self.bkeys:
            i = pad.find(" " + k + " ")
            if i >= 0:
                return self.brands[k], (pad[:i] + " " + pad[i + len(k) + 1:]).strip()
        ws = t.split()
        for n in (3, 2, 1):
            if len(ws) >= n:
                sk = skel("".join(ws[:n]))
                if len(sk) >= 4 and sk in self.sk2b:
                    return self.sk2b[sk], " ".join(ws[n:])
        for k in getattr(self, "lkeys", []):
            i = pad.find(" " + k + " ")
            if i >= 0:
                return self.learned[k], (pad[:i] + " " + pad[i + len(k) + 1:]).strip()
        return None, t


MANUAL_TR = {
    "milk": "لبن", "cheese": "جبنه", "oil": "زيت", "sunflower": "عباد", "corn": "ذره", "rice": "ارز", "pasta": "مكرونه", "sugar": "سكر",
    "flour": "دقيق", "tea": "شاي", "coffee": "قهوه", "salt": "ملح", "yogurt": "زبادي", "yoghurt": "زبادي", "butter": "زبده", "ghee": "سمن",
    "honey": "عسل", "jam": "مربي", "beans": "فول", "fava": "فول", "lentils": "عدس", "tuna": "تونه", "strawberry": "فراوله", "mango": "مانجو",
    "chocolate": "شيكولاته", "vanilla": "فانيليا", "banana": "موز", "caramel": "كراميل", "full": "كامل", "skimmed": "خالي", "skim": "خالي",
    "cream": "كريمه", "white": "ابيض", "brown": "بني", "basmati": "بسمتي", "egyptian": "مصري", "penne": "قلم", "spaghetti": "اسباجتي",
    "vermicelli": "شعريه", "macaroni": "مكرونه", "lactose": "لاكتوز", "free": "خالي", "light": "لايت", "lite": "لايت", "low": "قليل",
    "fat": "دسم", "rayeb": "رايب", "labneh": "لبنه", "feta": "فيتا", "cheddar": "شيدر", "mozzarella": "موتزاريلا", "roumy": "رومي",
    "romy": "رومي", "istanbouli": "اسطنبولي", "spread": "قابله", "slices": "شرائح", "olive": "زيتون", "olives": "زيتون", "green": "اخضر",
    "black": "اسود", "mayonnaise": "مايونيز", "ketchup": "كاتشب", "tomato": "طماطم", "paste": "صلصه", "sauce": "صوص", "cubes": "مكعبات",
    "powder": "بودره", "instant": "سريع", "chili": "حار", "spicy": "حار", "hot": "حار", "mint": "نعناع", "lemon": "ليمون",
    "orange": "برتقال", "apple": "تفاح", "peach": "خوخ", "pineapple": "اناناس", "coconut": "جوز", "hazelnut": "بندق", "cocoa": "كاكاو",
    "coffee": "قهوه", "garlic": "ثوم", "onion": "بصل", "cheddar": "شيدر", "lavender": "لافندر", "jasmine": "ياسمين", "rose": "ورد", "classic": "كلاسيك", "original": "اصلي", "natural": "طبيعي", "plain": "ساده",
}


COMMON = set("""زيت جبنه جبن لبن حليب مكرونه ارز رز سكر دقيق شاي قهوه ملح زبادي زبده سمن عسل مربي فول عدس تونه سردين زيتون صلصه كاتشب مايونيز
خل توابل بهارات خلطه بسكويت شيبسي شيكولاته عصير مياه بيض خبز توست تمر لب سوداني فشار ذره صويا بودره كريمه نودلز شوربه مرقه مكعبات
oil cheese milk pasta rice sugar flour tea coffee salt yogurt butter ghee honey jam beans tuna olives olive sauce ketchup mayonnaise
spices mix biscuits chips chocolate juice water eggs bread toast dates nuts corn powder cream noodles soup white black green red
premium extra super fresh natural organic gold golden classic original egyptian pure light full""".split())


def toks(t, raw=False):
    out = []
    for w in re.findall(r"[a-z\u0621-\u064a0-9'%.]+", t):
        w = w.strip(".'")
        if not w or w in STOP or len(w) < 2 and not w.isdigit():
            continue
        if not raw:
            for pre in ("وبال", "بال", "وال", "لل", "ال"):
                if w.startswith(pre) and len(w) - len(pre) >= 3:
                    w = w[len(pre):]; break
            w = SYN.get(w, w)
        out.append(w)
    return out


# هيكل الحروف الساكنة — عشان نقارن اسم مكتوب إنجليزي باسم عربي (Treats ↔ تريتس)
_AR_SK = {"ب": "b", "پ": "b", "ت": "t", "ط": "t", "ث": "s", "س": "s", "ص": "s", "ش": "x", "ج": "g", "چ": "g", "غ": "g", "گ": "g",
          "ك": "k", "ق": "k", "خ": "h", "ح": "h", "ه": "h", "د": "d", "ض": "d", "ذ": "z", "ز": "z", "ظ": "z", "ر": "r", "ف": "f",
          "ڤ": "f", "ل": "l", "م": "m", "ن": "n"}


def skel(w):
    if re.search("[a-z]", w):
        w = w.replace("sh", "x").replace("ch", "x").replace("ph", "f").replace("th", "t").replace("kh", "h").replace("gh", "g").replace("ck", "k")
        w = re.sub("c(?=[eiy])", "s", w).replace("c", "k").replace("q", "k").replace("j", "g").replace("v", "f").replace("p", "b").replace("x", "x")
        w = re.sub("[aeiouyw'0-9]", "", w)
        w = re.sub(r"(.)\1", r"\1", w)
        return w.rstrip("h") if len(w) > 2 else w
    out = "".join(_AR_SK.get(c, "") for c in w)
    out = re.sub(r"(.)\1", r"\1", out)
    return out.rstrip("h") if len(out) > 2 else out


def same_word(a, b):
    if a == b:
        return True
    la, lb = bool(re.search("[a-z]", a)), bool(re.search("[a-z]", b))
    if la != lb:   # لغتين مختلفتين: مقارنة بالحروف الساكنة
        sa, sb = skel(a), skel(b)
        return len(sa) >= 3 and len(sb) >= 3 and (sa == sb or (min(len(sa), len(sb)) >= 4 and lev(sa, sb) <= 1))
    if not la and min(len(a), len(b)) >= 5 and lev(a, b) <= 1:   # فاصوليا/فاصولياء
        return True
    return False


GENERIC = set("""فاخر فاخره سهل سهله الفتح فتح مجانا مجاني مجانًا بلاستيك زجاج عبوه لبن مكرونه premium easy open plastic glass
bottle jar can tin flavored flavor نكهه بطعم طعم طازج fresh egypt egyptian مصر original اصلي classic كلاسيك""".split())


def lev(a, b):
    if abs(len(a) - len(b)) > 2:
        return 9
    p = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        c = [i]
        for j, cb in enumerate(b, 1):
            c.append(min(p[j] + 1, c[j - 1] + 1, p[j - 1] + (ca != cb)))
        p = c
    return p[-1]


def crit(ws):
    """الكلمات الحساسة: دسم، خالي لاكتوز، النكهات."""
    s = set()
    j = " ".join(ws)
    for g, m in CRIT_GROUPS.items():
        for k, v in m.items():
            if v and re.search(r"(^| )" + re.escape(k) + r"( |$)", j):
                s.add(g + ":" + v)
    s |= {"f:" + w for w in ws if w in FLAVORS}
    return frozenset(s)


def crit_ok(a, b):
    return a == b


def prep(products, D):
    out = []
    for p in products:
        t = norm(p["title"])
        if "بالوزن" in t or "by weight" in t or "per kg" in t or "كومبو" in t or "combo" in t:
            continue
        sz = size_of(t)
        if not sz and p.get("url"):
            # سبينيس وغيره: الحجم ساعات مش في الاسم بس موجود في رابط المنتج (juhayna-full-cream-milk-200-ml)
            path = re.sub(r"^https?://[^/]+", "", p["url"]).split("?")[0]
            path = re.sub(r"/s/\d+/?$", "", path)
            sz = size_of(norm(re.sub(r"[-_/]+", " ", path.split("/")[-1] if path.split("/")[-1] else path)))
        bid, rest = D.brand(t)
        if not bid:
            continue
        ws = toks(strip_size(rest))
        ws = [D.tr.get(w, w) for w in ws]
        ws = [SYN.get(w, w) for w in ws]
        cr = crit(ws)
        if any(c.startswith("fat:") for c in cr):
            # «كامل الدسم» = «Full Cream»: نسبة الدسم بتتقارن في crit، فالكلمات دي مش لازم تتطابق حرفيا
            ws = [w for w in ws if w not in ("دسم", "كريمه", "نسبه")]
        if not ws:
            continue
        out.append({**p, "brand": bid, "size": sz, "ws": ws, "crit": cr})   # size=None → بيتطابق بس بالسعر (تحت)
    return out


EAN_IMG = re.compile(r"(?:EGY_|(?<![0-9]))(62[0-9]{11})(?![0-9])")


def ean_of(p):
    """باركود المنتج: هايبر وان رقم المنتج نفسه باركود، وطلبات وغيرها أحيانا اسم الصورة بيكون الباركود."""
    pid = p["id"].split(":", 1)[1]
    if p["store"] == "hyperone" and re.fullmatch(r"[0-9]{12,14}", pid):
        return pid.lstrip("0"), True
    img = p.get("image") or ""
    m = re.search(r"EGY_([0-9]{8,14})\.", img)
    if m:
        return m.group(1).lstrip("0"), True   # طلبات بتسمّي الصورة بالباركود بالظبط
    m = EAN_IMG.search(img)
    return (m.group(1), False) if m else (None, False)   # رقم في اسم صورة = دليل ضعيف (ممكن الصورة متشاركة)


def match(products, D, decisions=None):
    """يرجع (مجموعات مؤكدة، أزواج للمراجعة)."""
    decisions = decisions or {}
    P_all = prep(products, D)
    P = [p for p in P_all if p["size"]]
    NOSIZE = [p for p in P_all if not p["size"]]
    df = collections.Counter(w for p in P for w in set(p["ws"]))
    N = len(P) or 1
    idf = lambda w: math.log(N / (1 + df[w])) + 1

    def conflict(a, b):
        """نكهة/ريحة/نوع مختلف بين الاسمين (حتى لو الباركود واحد): Sweet Chili ≠ ريليش."""
        fa = {c for c in a["crit"] if c.startswith("f:")}
        fb = {c for c in b["crit"] if c.startswith("f:")}
        ga = {c for c in a["crit"] if not c.startswith("f:")}
        gb = {c for c in b["crit"] if not c.startswith("f:")}
        if (fa and fb and fa != fb) or (ga and gb and ga != gb):
            return True
        A, B = set(a["ws"]), set(b["ws"])
        xA = {w for w in A if not any(same_word(w, x) for x in B)} - GENERIC
        xB = {w for w in B if not any(same_word(w, x) for x in A)} - GENERIC
        ar = lambda ws: any(re.search("[\u0621-\u064a]", w) for w in ws)
        return bool((fa - fb and ar(xB)) or (fb - fa and ar(xA)))

    def sim(a, b):
        """1 = كل الكلمات المهمة متطابقة. 0.5 = طرف واحد فيه كلمة زيادة (للمراجعة). 0 = الطرفين فيهم كلمات مختلفة."""
        A, B = set(a["ws"]), set(b["ws"])
        mA = {w for w in A if any(same_word(w, x) for x in B)}
        mB = {w for w in B if any(same_word(w, x) for x in A)}
        xA, xB = A - mA - GENERIC, B - mB - GENERIC
        if not mA:
            return 0
        cov = sum(idf(w) for w in mA | mB) / (sum(idf(w) for w in A | B) or 1)
        if xA and xB:
            return 0
        if xA or xB:
            return 0.35 + 0.25 * cov
        return 0.7 + 0.3 * cov

    blocks = collections.defaultdict(list)
    for p in P:  # noqa
        blocks[(p["brand"], p["size"])].append(p)
    edges, review = [], []
    for key, ps in blocks.items():
        stores = {p["store"] for p in ps}
        if len(stores) < 2:
            continue
        cand = collections.defaultdict(list)
        for i, a in enumerate(ps):
            for b in ps[i + 1:]:
                if a["store"] == b["store"]:
                    continue
                pair = tuple(sorted((a["id"], b["id"])))
                dec = decisions.get(pair)
                if dec is False:
                    continue
                s = 1.0 if dec is True else (sim(a, b) if crit_ok(a["crit"], b["crit"]) else 0)
                if s <= 0:
                    continue
                cand[a["id"]].append((s, b)); cand[b["id"]].append((s, a))
        # أحسن مرشح من كل متجر، ولازم يكون متبادل (كل واحد أحسن اختيار للتاني)
        byid = {p["id"]: p for p in ps}

        def best(pid, store):
            xs = [(s, q) for s, q in cand[pid] if q["store"] == store]
            if not xs:
                return None
            xs.sort(key=lambda z: -z[0])
            dup = len(xs) > 1 and set(xs[0][1]["ws"]) == set(xs[1][1]["ws"]) and xs[0][1]["crit"] == xs[1][1]["crit"]
            if len(xs) > 1 and not dup and xs[0][0] - xs[1][0] < 0.08 and decisions.get(tuple(sorted((pid, xs[0][1]["id"])))) is not True:
                return ("tie", xs[0][0], xs[0][1])
            return ("ok", xs[0][0], xs[0][1])

        for pid, lst in cand.items():
            for store in {q["store"] for _, q in lst}:
                r = best(pid, store)
                if not r:
                    continue
                kind, s, q = r
                back = best(q["id"], byid[pid]["store"])
                if pid > q["id"]:
                    continue
                if kind == "ok" and back and back[0] == "ok" and back[2]["id"] == pid and s >= AUTO:
                    edges.append((s, pid, q["id"]))
                elif s >= REVIEW:
                    fa = {c for c in byid[pid]["crit"] if c.startswith("f:")}
                    fb = {c for c in q["crit"] if c.startswith("f:")}
                    if bool(fa) != bool(fb):
                        continue   # سادة قدام بطعم (فيتا سادة ≠ فيتا بالشيدر) = منتج تاني، مش محتاج مراجعة
                    review.append((round(s, 3), pid, q["id"]))
    price = {p["id"]: regular(p) for p in P}
    ok_edges = []
    for s_, a, b in edges:
        lo, hi = sorted((price[a], price[b]))
        if (lo > 0 and hi / lo <= MAX_RATIO) or decisions.get(tuple(sorted((a, b)))) is True:
            ok_edges.append((s_, a, b))
        else:
            review.append((round(s_, 3), a, b))   # فرق سعر كبير = غالبا حجم/نوع مختلف → مراجعة
    # باركود: نفس الباركود + نفس الحجم (لو الاتنين مكتوب حجمهم) = نفس المنتج
    byean = collections.defaultdict(list)
    prepped = {p["id"]: p for p in P_all}
    for p in products:
        e, strong = ean_of(p)
        if e:
            byean[e].append((p, strong))
    for e, ps in byean.items():
        for i, (a, sa_) in enumerate(ps):
            for b, sb_ in ps[i + 1:]:
                if a["store"] == b["store"] or decisions.get(tuple(sorted((a["id"], b["id"])))) is False:
                    continue
                sa, sb = size_of(norm(a["title"])), size_of(norm(b["title"]))
                if sa and sb and sa[:3] != sb[:3]:
                    continue
                A, B = prepped.get(a["id"]), prepped.get(b["id"])
                if A and B and conflict(A, B):
                    continue   # حتى الباركود القوي: لو الاسمين بيقولوا حاجتين مختلفين (Sweet Chili ≠ ريليش) → لا
                if not (sa_ and sb_):
                    # باركود ضعيف: لازم كمان الاسمين مايتعارضوش (نفس النوع/النكهة/الريحة)
                    A, B = prepped.get(a["id"]), prepped.get(b["id"])
                    if not (A and B and A["brand"] == B["brand"] and crit_ok(A["crit"], B["crit"]) and sim(A, B) >= 0.35):
                        continue
                ok_edges.append((2.0, a["id"], b["id"]))
    store_of = {p["id"]: p["store"] for p in products}
    base = {p["id"]: regular(p) for p in products}
    # اللي اتراجع واتأكد إنه نفس المنتج (من شاشة المراجعة) بيدخل على طول، من غير حارس السعر
    approved = set()
    for (x, y), ok in decisions.items():
        if ok and x in store_of and y in store_of and store_of[x] != store_of[y]:
            ok_edges.append((3.0, x, y)); approved |= {x, y}
    groups = union(ok_edges, store_of, base, approved)

    # منتجات من غير حجم (نون مينتس مثلا): بنضمها بس لو نفس الماركة ونفس الوصف بالظبط، وسعرها العادي قريب (±١٠٪)
    # من حجم واحد بس من المنتج ده، وكل الأحجام التانية بعيدة عنها (+٣٥٪) — غير كده مفيش مطابقة
    gid_of = {x: g for g, ms in groups.items() for x in ms}
    units = collections.defaultdict(set)
    for p in P:
        units[gid_of.get(p["id"], p["id"])].add(p["id"])
    byid = {p["id"]: p for p in P}
    ubrand = collections.defaultdict(set)
    for u, ms in units.items():
        for m in ms:
            ubrand[byid[m]["brand"]].add(u)
    for p in NOSIZE:
        if p["id"] in gid_of:
            continue
        cands = []
        for u in ubrand.get(p["brand"], ()):
            ms = units[u]
            if any(store_of[m] == p["store"] for m in ms):
                continue
            same = [byid[m] for m in ms if byid[m]["brand"] == p["brand"] and byid[m]["crit"] == p["crit"] and sim(p, byid[m]) >= AUTO]
            if not same:
                continue
            ps = sorted(base[m] for m in ms if base[m] > 0)
            if ps:
                cands.append((abs(base[p["id"]] - ps[len(ps) // 2]) / ps[len(ps) // 2], u))
        if not cands:
            continue
        cands.sort()
        # نفس الوصف لازم يكون له أحجام تانية معروفة نقيسها، عشان نعرف إن السعر بيفرّق بينها
        sizes_known = {byid[m]["size"] for _, u in cands for m in units[u] if byid[m]["size"]}
        d1 = cands[0][0]
        d2 = cands[1][0] if len(cands) > 1 else None
        if (d2 is None and len(sizes_known) == 1 and d1 <= 0.06) or (d2 is not None and ((d1 <= 0.06 and d2 >= 0.20) or (d1 <= 0.10 and d2 >= 0.35))):
            u = cands[0][1]
            if decisions.get(tuple(sorted((p["id"], next(iter(units[u])))))) is False:
                continue
            units[u].add(p["id"]); byid[p["id"]] = p
            g = gid_of.get(next(iter(units[u] - {p["id"]})))
            if g is not None:
                groups[g].add(p["id"])
            else:
                groups[min(units[u])] = set(units[u])
            for x in units[u]:
                gid_of[x] = g if g is not None else min(units[u])
    groups = {g: ms for g, ms in groups.items() if len({store_of[x] for x in ms}) >= 2}
    return groups, review, P


def regular(p):
    """السعر العادي (قبل الخصم لو فيه خصم): حارس السعر بيقارن ده، عشان العروض اللقطة متتشالش."""
    pr, lp = float(p.get("price") or 0), float(p.get("list_price") or 0)
    return lp if lp > pr else pr


MAX_RATIO = 1.6


AUTO, REVIEW = 0.7, 0.35


def union(edges, store_of, price=None, approved=frozenset()):
    """يجمع الأزواج في مجموعات؛ المجموعة متاخدش أكتر من منتج من نفس المتجر (الأقوى الأول)."""
    gid, members = {}, {}
    for s, a, b in sorted(edges, reverse=True):
        ga, gb = gid.get(a), gid.get(b)
        if ga is None and gb is None:
            g = a; gid[a] = gid[b] = g; members[g] = {a, b}
        elif ga is not None and gb is not None:
            if ga == gb:
                continue
            sa = {store_of[x] for x in members[ga]}; sb = {store_of[x] for x in members[gb]}
            if sa & sb:
                continue
            for x in members[gb]:
                gid[x] = ga
            members[ga] |= members.pop(gb)
        else:
            g = ga if ga is not None else gb
            new = b if ga is not None else a
            if store_of[new] in {store_of[x] for x in members[g]}:
                continue
            gid[new] = g; members[g].add(new)
    if price:   # حارس السعر على المجموعة كلها كمان
        for g in list(members):
            ps = [price[x] for x in members[g] if price[x] > 0]
            if not ps or (max(ps) / min(ps) > MAX_RATIO and not (members[g] & approved)):
                del members[g]
    return members
