"""مطابقة نفس المنتج بين المتاجر (مقارنة الأسعار).

القاعدة: لو مش متأكدين إن ده نفس المنتج بالظبط → مفيش مطابقة.
شروط إجبارية: نفس الماركة + نفس الحجم بالظبط + نفس عدد العبوات + نفس كلمات النوع (دسم/نكهة/...).
بعدها درجة تشابه للكلمات الباقية (بالعربي، والإنجليزي بيتترجم بقاموس متعلم من أسماء بريد فاست المزدوجة).
"""
import re, math, collections, unicodedata
from en_ar import EN_AR

AR_DIG = str.maketrans("٠١٢٣٤٥٦٧٨٩٫", "0123456789.")
DIAC = re.compile(r"[\u064B-\u0652\u0640]")


def norm(s):
    s = unicodedata.normalize("NFKC", s or "").translate(AR_DIG).lower()
    s = re.sub("[\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff\u00ad]", "", s)   # حروف مخفية جوه الاسم («ري​جينا»)
    s = DIAC.sub("", s)
    s = re.sub("[أإآٱ]", "ا", s).replace("ة", "ه").replace("ى", "ي").replace("ؤ", "و").replace("ئ", "ي")
    s = re.sub(r"semi[- ]skimmed", "half fat", s)
    s = s.replace("&", " and ").replace("’", "'").replace("`", "'")
    return s


# ───────── الحجم ─────────
UNITS = {  # → (نوع, معامل للتحويل لجرام/مل/قطعة)
    "g": ("w", 1), "gm": ("w", 1), "gr": ("w", 1), "grs": ("w", 1), "gram": ("w", 1), "grams": ("w", 1), "gms": ("w", 1),
    "جم": ("w", 1), "جرام": ("w", 1), "غرام": ("w", 1), "غ": ("w", 1), "غم": ("w", 1), "جرامًا": ("w", 1), "غرامًا": ("w", 1), "جر": ("w", 1), "جم.": ("w", 1), "جرامات": ("w", 1), "ج": ("w", 1),
    "kg": ("w", 1000), "k": ("w", 1000), "kgs": ("w", 1000), "كجم": ("w", 1000), "كيلو": ("w", 1000), "كغ": ("w", 1000), "كيلوجرام": ("w", 1000), "كج": ("w", 1000),
    "ml": ("v", 1), "مل": ("v", 1), "مللي": ("v", 1), "ملي": ("v", 1), "ملل": ("v", 1),
    "l": ("v", 1000), "ltr": ("v", 1000), "lt": ("v", 1000), "liter": ("v", 1000), "litre": ("v", 1000), "liters": ("v", 1000),
    "لتر": ("v", 1000), "ل": ("v", 1000), "لترات": ("v", 1000), "لتر.": ("v", 1000), "لتلر": ("v", 1000), "ليتر": ("v", 1000), "مليلتر": ("v", 1), "ملليلتر": ("v", 1), "مليلتر.": ("v", 1),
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
COUNT_RE = re.compile(r"(?<![\w.])(\d{1,3})\s*(?:pcs|pc|pieces|piece|pads|pad|sachets|sachet|bags|tea bags|tablets|tabs|capsules|caps|diapers|wipes|sheets|rolls|"
                      r"قطعه|قطعة|قطع|حفاضه|حفاضات|حفاضة|منديل|مناديل|فوطه|فوط|فتله|فتلة|فلته|فلتة|ظرف|اظرف|كيس|اكياس|ساشيه|ساشيهات|كبسوله|كبسولات|قرص|اقراص|رغيف|ارغفه|لفه|رول|بيضه|بيضات)(?![a-z\u0621-\u064a])")


def size_of(t):
    """يرجع (نوع، كمية بالجرام/المل، عدد العبوات، علامة عرض زي 5+1) أو None لو مش واضح."""
    sizes = [(UNITS[u][0], round(float(q) * UNITS[u][1], 1)) for q, u in SIZE_RE.findall(t)]
    sizes = [s for s in sizes if s[1] > 0]
    if not sizes:
        # «(لتر)» / «- كيلو» من غير رقم = 1
        m = re.search(r"(?:^|[\s(\-])(لتر|كيلو|liter|litre|kg)(?:[\s)]|$)", t)
        if m:
            sizes = [UNITS[m.group(1)][0:1] + (UNITS[m.group(1)][1] * 1.0,)]
    if not sizes:
        # منتجات بالعدد (فوط، حفاضات، مناديل، أكياس شاي، قطع): العدد هو الحجم
        m = COUNT_RE.search(t)
        if m:
            return ("n", float(m.group(1)), 1, "")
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
    t = COUNT_RE.sub(" ", t)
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
    "باودر": "بودره", "مسحوق": "بودره", "فيجي": "خضروات", "خضراوات": "خضروات", "خضار": "خضروات", "ورق": "مناديل", "فواره": "فوار",
    "غازيه": "فوار", "غازي": "فوار", "شيبسي": "شيبس", "لفه": "رول", "لفات": "رول", "منديل": "مناديل", "جيل": "جل", "بخاخ": "سبراي",
    "اسبراي": "سبراي", "رشاش": "سبراي", "معطرات": "معطر", "شامبوو": "شامبو", "اسود": "اسود", "بالخضروات": "خضروات", "بالجبنه": "جبنه",
    "تشيلي": "حار", "شطه": "حار", "تشيكن": "دجاج", "بيور": "نقي", "ميني": "صغير", "صغيره": "صغير", "بالحبهان": "حبهان", "بالهيل": "حبهان",
    "هيل": "حبهان", "اخوان": "bros",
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
ريحان شيا كينوا خضروات حبهان هيل دجاج فراخ لحم لحمه بقري سمك تونه رايب شاي قهوه كاكاو كابتشينو لاتيه موكا بيستاشيو فستق لوز بلح تمر مكسرات""".split())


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


# مرادفات اتراجعت يدوي (اتطلعت من مقارنة كل منتجات الموقع: كلمة مكان كلمة لنفس الماركة والحجم)
SAME = {}
for _g in """صودا فوار سودا|ميكس مكس خليط مشكل|بقري بيف|لحم لحمه|اطفال بيبي|استحمام شاور|طبخ طهي cooking|خفق whipping|كرز كريز|فشار فيشار
طبيعيه معدنيه|سيروم مصل|دبس عسل|دارك غامقه غامق داكن|خبز عيش|حلقات خواتم|بهارات توابل|كمثري pear|leaves ورق|قطع chunks|يد يدين ليدين|كبد كبده
هاوس هاووس|ني نيء|ميديم وسط متوسطه medium|مدشوش مجروش|مايو مايونيز|لورا لورو|ليمون يمون|مقاومه لمقاومه مكافح ضد|لتفتيح مفتح تفتيح|كعك كعكه كيكه
كلور مبيض|كرنش مقرمش كرسبي كرانشي كرنشي crispy crunchy|كراكرز مقرمشات سناكس|فوسيللي فيوزيللي فوسيلي|فن مرح|فلورز فلاور زهور|فرنك فرنكورتر
فرنساوي فرنسيه|فاكهه فواكه فروت|طازه فريش طازج طازجه|شيكولاته شوكو شوكوس شوكليت|شعر هير|شراب شربات سيروب سيرب|سجق سوسيس|سباجتي اسباجتي اسباجيتي سباجيتي سباغيتي
هوت ساخنه|قاع bottoms|كوفي قهوه|فوط فوطه|مدخنين سموكرز|تايم تيم|مون قمر moonlight|سبلاش معطر|دابل دبل|لوز الموند|فراخ دجاج|بيض eggs|مركز concentrated
رجيم ريجيم regime|جبن جبنه|برايحه رايحه|موالح citrus|لانشون luncheon|بني اسمر brown|سكويز squeeze|محلاه sweet|كورن ذره|ميني صغير mini|doha ضحي|almarai مراعي|farms مزارع فارمز|dina دينا|abu ابو|auf عوف|schweppes شويبس|hero هيرو|wadi وادي|food فوود فودز فود|bake بيك|rich ريتش|atyab اطياب
beyti بيتي|royal رويال ملكي|بار لوح bar|isis ايزيس|clorox كلوركس|milkman ميلكمان|moussy موسي|sun سن صن|top توب|mood موود|don دون|sham شام|bab باب|maggi ماجي|ariel اريال
sunshine شاين|olio اوليو|kiri كيري|windex ويندكس|tide تايد|nivea نيفيا|rani راني|givrex جيفركس جيفريكس|danone دانون|afia عافيه|todo تودو|flickers فليكرز|obour عبور
regina ريجينا|reefy ريفي|v7 7|float فلوت حبيبات|camay كامي|axe اكس|temptation تيمبتيشن تمبتيشن تمبتشن|pepsi بيبسي|galaxy جالاكسي جالكسي جلاكسي|dill شبت|bebeto بيبيتو بيبتو
arosa عروسه|winky وينكي|vexlon فيكسلون|real ريال|oxi اوكسي|johnson's جونسون چونسون|bull بل بول|ريدبل redbull|sea سي|helwa حلوه|taco تاكو|squared مربعات|shoe حذاء احذيه|polish ورنيش
rhodes رودس|rawaby روابي|pringles برينجلز برنجلز|power باور|lux لوكس|chefy شيفي|bennu بنو|skittles سكيتلز سكيتلس سكتلز|tic تيك|tac تاك|sandwich ساندوتش ساندويتش سندوتش ساندويش
reef ريف|razz راز|papia بابيا|lino لينو|koki كوكي|halo هالو|fury فيوري|fino فينو|eva ايفا ايڤا|dew ديو|delight ديلايت|cook's كوكس|7up اب|breeze بريز نسيم|spring سبرينج ربيع
twinkies توينكيز|treats تريتس|tenders تندر|temmy's تيميز|spinach سبانخ|sayadia صياديه|queen كوين|purified مصفي|ogx او جي اكس|max ماكس|leaf ليف|omega اوميجا|good جود
fusili فوزيلي فوسيلي|funday فانداي|fancy فاخر فاخره|express اكسبريس|elbows elbow هلاليه كوع|dove دوف|dent دينت|daria دريا داريا|clinic كلينيك كلينك|chill تشيل|chato شاتو|care كير
briki بريكي|brazilian برازيلي|bobana بوبانا|bahi باهي|beauty بيوتي|juhayna جهينه|domty دومتي|halwani حلواني|lamar لمار|knorr كنور|heinz هاينز|cadbury كادبوري|dettol ديتول|vitrac فيتراك
dobella دوبيلا|shaheen شاهين|imtenan امتنان|italiano ايطاليانو ايتاليانو|molto مولتو|shahd شهد|panda باندا|avanti افانتي|basma بسمه|montana مونتانا|americana امريكانا|bonjorno بونجورنو
nescafe نسكافيه نيسكافيه نسكافيا|loacker لواكر لوكر|lipton ليبتون|pampers بامبرز|signal سيجنال|vatika فاتيكا|garnier غارنييه جارنييه|zamzam زمزم|persil برسيل|glade جليد غليد
fairy فيري|frida فريدا|dreem دريم|chipsy شيبسي|tiger تايجر|yopolis يوبوليس|jammies ياميز جاميز|harvest هارفست هارفيست|maram مرام|panting بانتين|pantene بانتين|sunsilk صانسيلك صنسيلك
elvive الفيف|rexona ريكسونا|always اولويز الويز|carefree كيرفري|downy داوني|comfort كمفورت|high عالي|protein بروتين|low منخفض قليل|cool كول|deep ديب عميق|smooth سموث|skin سكين بشره
spf حمايه|colors الوان ملونه|parfum برفان برفيوم بارفان|eau او|lobes فصوص|slim رفيعه|hard ناشف جامد|active اكتيف|fall تساقط|wild بري|ruffle مضلعه|excellence اكسلانس|عشبي اعشاب
حريمي نساء للنساء|رجالي رجال للرجال|ونسون جونسون|سلفر silver|موتزاريلا موزاريلا متزاريلا موزريلا|كزبره كسبره|جاسمين ياسمين|جولدن ذهبي جولد golden|سبايسي حار حاره|شيل تشيل|تيشو مناديل|فايق الترا
كلوت بانتس بنطال|اقمشه ملابس|بودي جسم للجسم|جو للجو هواء|محلاه حلوه|كريمه قشطه كشته|شعريه نودلز شعيريه|فطيره باتيه|طحينيه طحينه|سحوق مسحوق بودره|منعشه انتعاش فريش منعش|مبشور مبشوره|صياديه صيادية""".replace("\n", "|").split("|"):
    for _w in _g.split():
        SAME.setdefault(_w, set()).add(_g)


def same_word(a, b):
    if a == b:
        return True
    if a in SAME and b in SAME and SAME[a] & SAME[b]:
        return True
    x, y = sorted((a, b), key=len)
    if (len(x) >= 4 and y == x + "ه") or (len(x) >= 3 and y == "و" + x):   # مجمد/مجمده، موز/وموز
        return True
    la, lb = bool(re.search("[a-z]", a)), bool(re.search("[a-z]", b))
    if la != lb:   # لغتين مختلفتين: مقارنة بالحروف الساكنة
        sa, sb = skel(a), skel(b)
        return len(sa) >= 3 and len(sb) >= 3 and (sa == sb or (min(len(sa), len(sb)) >= 4 and lev(sa, sb) <= 1))
    if not la and min(len(a), len(b)) >= 5 and lev(a, b) <= 1:   # فاصوليا/فاصولياء
        return True
    return False


GENERIC = set("""برايحه رايحه رايحة بعبير عبير بنكهه بطعم نكهات خال مواد حافظه اضافات برايحة nestle نستله bros brothers برطمان علبه كيس زجاجه عبوه كانز كان تترا باك بلاستيك jar box pack can bottle tin sachets bags
فاخر فاخره سهل سهله الفتح فتح مجانا مجاني مجانًا بلاستيك زجاج عبوه لبن مكرونه premium easy open plastic glass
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
        alt = {}
        tws = []
        for w in ws:
            t2 = MANUAL_TR.get(w) or EN_AR.get(w) or D.tr.get(w, w)
            if t2 != w:
                alt.setdefault(t2, set()).add(w)   # الكلمة الإنجليزي الأصلية: «Pure» ممكن تتكتب «بيور» مش «نقي»
            tws.append(t2)
        ws = tws
        ws = [SYN.get(w, w) for w in ws]
        if "حار" in ws and "فلفل" in ws:
            ws = [w for w in ws if w != "فلفل"]   # فلفل تشيلي / فلفل حار = حار
        cr = crit(ws)
        if any(c.startswith("fat:") for c in cr):
            # «كامل الدسم» = «Full Cream»: نسبة الدسم بتتقارن في crit، فالكلمات دي مش لازم تتطابق حرفيا
            ws = [w for w in ws if w not in ("دسم", "كريمه", "نسبه")]
        if not ws:
            continue
        alt = {SYN.get(k, k): v for k, v in alt.items()}
        out.append({**p, "brand": bid, "size": sz, "ws": ws, "crit": cr, "alt": alt})   # size=None → بيتطابق بس بالسعر (تحت)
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
        z = p["size"]
        blocks[(p["brand"], ("m",) + tuple(z[1:]) if z[0] in "wv" else z)].append(p)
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
    soft = []
    ok_edges += weighted_tier(blocks, ok_edges, decisions, conflict, base, soft)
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
    nosize_tier(NOSIZE, P, groups, gid_of, store_of, base, decisions, conflict)
    groups = {g: ms for g, ms in groups.items() if len({store_of[x] for x in ms}) >= 2}
    # الطبقة العامة (من غير الاعتماد على الماركة) — مرتين عشان المجموعات بتكبر
    import gtier
    grev = []
    for _ in range(2):
        auto, grev = gtier.run(products, D, groups, decisions)
        fin = {x: g for g, ms in groups.items() for x in ms}
        for v, a, b in auto:
            ga, gb = fin.get(a, a), fin.get(b, b)
            A, B = groups.get(ga, {a}), groups.get(gb, {b})
            if ga == gb or {store_of[x] for x in A} & {store_of[x] for x in B}:
                continue
            if any(decisions.get(tuple(sorted((x, y)))) is False for x in A for y in B):
                continue
            pr = [base[x] for x in A | B if base.get(x)]
            if max(pr) / min(pr) > 2 and not (A | B) & approved:
                continue
            new = set(A) | set(B)
            groups.pop(ga, None); groups.pop(gb, None); groups[ga] = new
            for x in new:
                fin[x] = ga
    size_guard(groups, products, store_of, base)
    for g, ms in list(groups.items()):   # منتج واحد بس لكل متجر في المجموعة: الأقرب لسعر الباقيين
        seen_st = collections.defaultdict(list)
        for x in ms:
            seen_st[store_of[x]].append(x)
        med = sorted(base[x] for x in ms)[len(ms) // 2]
        for L in seen_st.values():
            for x in sorted(L, key=lambda x: (abs(base[x] - med), x))[1:]:
                ms.discard(x)
        if len(seen_st) < 2:
            del groups[g]
    review = [(r[0], r[1], r[2]) for r in grev]
    fin = {x: g for g, ms in groups.items() for x in ms}
    seen = {tuple(sorted(r[1:3])) for r in review}
    for v, a, b in soft:
        k = tuple(sorted((a, b)))
        lo, hi = sorted((base[a], base[b]))
        full = lambda x, y: fin.get(x) is not None and any(store_of[m] == store_of[y] for m in groups[fin[x]])
        if k in seen or k in decisions or full(a, b) or full(b, a) or not lo or hi / lo > MAX_RATIO:
            continue
        seen.add(k); review.append((v, a, b))
    return groups, review, P


W_MIN, W_MARGIN, W_RATIO, W_DIST = 0.5, 0.12, 1.5, 0.9
TRACE = set()
# كلمات بتوصف نوع المنتج مش نكهته (قهوة نسكافيه = نسكافيه): مش لازم تتكتب في الاسمين
TYPEW = set("جبنه دجاج فراخ لحم لحمه بقري سمك تونه شاي قهوه كاكاو طبيعي ساده بسمتي مصري امريكي شرقي فرن بنكهه خضروات رايب".split())
LOW = set("""عصير مشروب بودره منتج طبيعي سريع تحضير التحضير ذوبان الذوبان لبشره بشره جديد اصلي مميز لذيذ صحي اقتصادي عائلي
drink juice""".split())


def tcrit(p):
    return frozenset(c for c in p["crit"] if not (c.startswith("f:") and c[2:] in TYPEW))


def contrast_pairs(blocks):
    """كلمتين بيفرّقوا بين منتجين في نفس المتجر ونفس الماركة والحجم (فراولة/مانجو، شامبو/بلسم) = مش مرادفات."""
    out = set()
    for ps in blocks.values():
        by = collections.defaultdict(set)
        for p in ps:
            by[p["store"]].add(frozenset(w for w in p["ws"] if w not in GENERIC and w not in LOW))
        for sets in by.values():
            L = list(sets)
            for i, A in enumerate(L):
                for B in L[i + 1:]:
                    if len(A - B) == 1 and len(B - A) == 1 and A & B:
                        out.add(tuple(sorted((next(iter(A - B)), next(iter(B - A))))))
    return out


def weighted_tier(blocks, edges, decisions, conflict, base, soft):
    """طبقة تانية: جوه نفس (الماركة، الحجم) — الكلمات اللي بتفرّق بين منتجات الماركة دي ليها وزن عالي،
    والكلمات اللي في كل منتجاتها (طبيعي، مشروب، سريع التحضير) وزنها قليل. بنربط الأحسن مع الأحسن بين كل متجرين
    بشرط فرق واضح عن المرشح التاني، ومفيش تعارض نكهة/نوع، والسعر العادي قريب."""
    have = collections.defaultdict(set)   # id → متاجر مربوط بيها خلاص
    sto = {}
    for ps in blocks.values():
        for p in ps:
            sto[p["id"]] = p["store"]
    for _, a, b in edges:
        if a in sto and b in sto:
            have[a].add(sto[b]); have[b].add(sto[a])
    bdf, bn = collections.defaultdict(collections.Counter), collections.Counter()
    for (br, _), ps in blocks.items():
        for p in ps:
            bn[br] += 1
            for w in set(p["ws"]):
                bdf[br][w] += 1
    contrast = contrast_pairs(blocks)
    out = []
    for (br, _), ps in blocks.items():
        if len({p["store"] for p in ps}) < 2:
            continue
        n = bn[br]
        wt = lambda w: 0.1 if w in GENERIC else min(0.3, max(0.15, math.log((n + 1) / (bdf[br][w] + 0.5)))) if w in LOW else max(0.15, math.log((n + 1) / (bdf[br][w] + 0.5)))

        def sw(w, p, x, q):
            fa = {w} | p.get("alt", {}).get(w, set())
            fb = {x} | q.get("alt", {}).get(x, set())
            return any(same_word(f, g) for f in fa for g in fb)

        def raw(a, b):
            A, B = set(a["ws"]), set(b["ws"])
            mA = [w for w in A if any(sw(w, a, x, b) for x in B)]
            mB = [w for w in B if any(sw(w, b, x, a) for x in A)]
            tot = sum(map(wt, A)) + sum(map(wt, B))
            v = (sum(map(wt, mA)) + sum(map(wt, mB))) / tot if tot else 0
            return v, [w for w in A - set(mA) if w not in GENERIC and wt(w) >= W_DIST], [w for w in B - set(mB) if w not in GENERIC and wt(w) >= W_DIST]

        def score(a, b, sibA, sibB):
            v, xA, xB = raw(a, b)
            if xA and xB:
                # كل واحد فيه كلمة مميزة مش في التاني: عمره ما بيتربط لوحده؛ لو مش تناقض معروف (شامبو/بلسم) بيروح للمراجعة
                if v >= 0.45 and len(xA) <= 3 and len(xB) <= 3 and not any(tuple(sorted((x, y))) in contrast for x in xA for y in xB):
                    soft.append((round(v, 3), a["id"], b["id"]))
                return 0
            # كلمة مميزة في واحد بس، والمتجر التاني فيه منتج تاني فيه الكلمة دي وأقرب → ده شريكه، مش ده
            for w in xA:
                if any(any(sw(w, a, y, q) for y in q["ws"]) and raw(a, q)[0] >= v for q in sibB):
                    return 0
            for w in xB:
                if any(any(sw(w, b, y, q) for y in q["ws"]) and raw(q, b)[0] >= v for q in sibA):
                    return 0
            return v

        bystore = collections.defaultdict(list)
        for p in ps:
            bystore[p["store"]].append(p)
        stores = sorted(bystore)
        for i, S in enumerate(stores):
            for T in stores[i + 1:]:
                sc = {}
                for a in bystore[S]:
                    for b in bystore[T]:
                        pair = tuple(sorted((a["id"], b["id"])))
                        if decisions.get(pair) is False or tcrit(a) != tcrit(b) or conflict(a, b):
                            continue
                        x = score(a, b, [q for q in bystore[S] if q is not a], [q for q in bystore[T] if q is not b])
                        if TRACE and (a["id"] in TRACE or b["id"] in TRACE):
                            print("  TR", a["title"][:40], "|", b["title"][:40], round(x, 2), raw(a, b))
                        if x >= W_MIN:
                            sc[(a["id"], b["id"])] = x
                if not sc:
                    continue
                best_a, best_b = collections.defaultdict(list), collections.defaultdict(list)
                for (x, y), v in sc.items():
                    g = -abs(math.log(max(base.get(x, 0), .01) / max(base.get(y, 0), .01)))
                    best_a[x].append((v, g, y)); best_b[y].append((v, g, x))
                txt = {p["id"]: frozenset(p["ws"]) for p in bystore[S] + bystore[T]}

                def clear(lst, chosen):
                    lst = sorted(lst, reverse=True)
                    rest = [v for v, _, z in lst[1:] if txt[z] != txt[chosen]]   # نسخة مكررة في نفس المتجر مش منافس
                    return not rest or lst[0][0] - rest[0] >= W_MARGIN
                for (x, y), v in sorted(sc.items(), key=lambda z: -z[1]):
                    tr = TRACE and (x in TRACE or y in TRACE)
                    if T in have[x] or S in have[y]:
                        if tr:
                            print("  TR skip-have", x, y)
                        continue
                    if tr:
                        print("  TR cand", x, y, round(v, 2), max(best_a[x]), max(best_b[y]), clear(best_a[x], y), clear(best_b[y], x), base.get(x), base.get(y))
                    if max(best_a[x])[2] != y or max(best_b[y])[2] != x:
                        continue
                    if not (clear(best_a[x], y) and clear(best_b[y], x)):
                        continue
                    lo, hi = sorted((base.get(x, 0), base.get(y, 0)))
                    if not (lo > 0 and hi / lo <= W_RATIO):
                        continue
                    out.append((1.5, x, y)); have[x].add(T); have[y].add(S)
    return out


def size_guard(groups, products, store_of, base):
    """آخر حارس: مجموعة واحدة = حجم واحد. لو فيها أحجام مكتوبة مختلفة (١٥٢ جم مع ١٧٤ جم) بنسيب الحجم اللي عليه الأغلبية
    ونطلّع الباقي. (فرق لحد ٦٪ بيتقبل: ٦٢٥ و٦٥٠ جم لنفس البرطمان)."""
    T = {p["id"]: p for p in products}
    for g, ms in list(groups.items()):
        sz = {}
        for x in ms:
            z = size_of(norm(T[x]["title"])) if x in T else None
            if z:
                sz[x] = ("m" if z[0] in "wv" else "n", z[1] * (z[2] if z[0] in "wv" else 1), z[1])
        for kind in ("m", "n"):
            L = [x for x in sz if sz[x][0] == kind]
            if len(L) < 2:
                continue
            near = lambda a, b: any(max(u, v) / max(min(u, v), .001) <= 1.06 for u in sz[a][1:] for v in sz[b][1:])
            best = max(L, key=lambda a: (sum(near(a, b) for b in L), a))
            for x in L:
                if not near(best, x):
                    ms.discard(x)
        if len({store_of[x] for x in ms}) < 2:
            del groups[g]


class Scorer:
    """نفس حساب الطبقة الموزونة، على مستوى الماركة كلها (كل الأحجام)."""

    def __init__(self, ps):
        self.df, self.n = collections.defaultdict(collections.Counter), collections.Counter()
        for p in ps:
            self.n[p["brand"]] += 1
            for w in set(p["ws"]):
                self.df[p["brand"]][w] += 1

    def wt(self, br, w):
        if w in GENERIC:
            return 0.1
        v = max(0.15, math.log((self.n[br] + 1) / (self.df[br][w] + 0.5)))
        return min(0.3, v) if w in LOW else v

    @staticmethod
    def sw(w, p, x, q):
        fa = {w} | p.get("alt", {}).get(w, set())
        fb = {x} | q.get("alt", {}).get(x, set())
        return any(same_word(f, g) for f in fa for g in fb)

    def raw(self, a, b):
        br = a["brand"]
        A, B = set(a["ws"]), set(b["ws"])
        mA = [w for w in A if any(self.sw(w, a, x, b) for x in B)]
        mB = [w for w in B if any(self.sw(w, b, x, a) for x in A)]
        tot = sum(self.wt(br, w) for w in A) + sum(self.wt(br, w) for w in B)
        v = (sum(self.wt(br, w) for w in mA) + sum(self.wt(br, w) for w in mB)) / tot if tot else 0
        xA = [w for w in A - set(mA) if w not in GENERIC and self.wt(br, w) >= W_DIST]
        xB = [w for w in B - set(mB) if w not in GENERIC and self.wt(br, w) >= W_DIST]
        return v, xA, xB


NS_MIN = 0.62


def nosize_tier(NOSIZE, P, groups, gid_of, store_of, base, decisions, conflict):
    """منتجات من غير حجم في الاسم (نون مينتس): بنلاقي أقرب منتج بنفس الماركة والوصف (بالطريقة الموزونة)،
    ولو الوصف ده موجود بأكتر من حجم، السعر هو اللي بيحدد الحجم — ولازم يكون واضح، غير كده مفيش مطابقة."""
    sc = Scorer(P + NOSIZE)
    byid = {p["id"]: p for p in P + NOSIZE}
    units = collections.defaultdict(set)
    for p in P:
        units[gid_of.get(p["id"], p["id"])].add(p["id"])
    for g, ms in groups.items():   # اللي اتضم قبل كده من غير حجم برضه جزء من المجموعة (عشان مايتكررش متجر)
        units[g] |= set(ms)
    ubrand = collections.defaultdict(set)
    for u, ms in units.items():
        for m in ms:
            if m in byid:
                ubrand[byid[m]["brand"]].add(u)
    for p in NOSIZE:
        if p["id"] in gid_of:
            continue
        cand = []
        for u in ubrand.get(p["brand"], ()):
            ms = [byid[m] for m in units[u] if m in byid]
            if any(store_of.get(m) == p["store"] for m in units[u]):
                continue
            ms = [m for m in ms if m.get("size")]
            best = 0
            for m in ms:
                if tcrit(m) != tcrit(p) or conflict(p, m) or decisions.get(tuple(sorted((p["id"], m["id"])))) is False:
                    best = -1; break
                v, xA, xB = sc.raw(p, m)
                if xA and xB:
                    best = -1; break
                best = max(best, v)
            if best >= NS_MIN:
                cand.append((best, u))
        if not cand:
            continue
        top = max(v for v, _ in cand)
        near = [u for v, u in cand if v >= top - 0.1]   # نفس الوصف بأحجام مختلفة غالبا
        far = [v for v, u in cand if v < top - 0.1]
        if far and max(far) >= top - 0.15:
            continue   # مش واضح أنهي منتج
        pr = base.get(p["id"], 0)
        if pr <= 0:
            continue
        ds = []
        for u in near:
            ps = sorted(base[m] for m in units[u] if base.get(m, 0) > 0)
            if ps:
                med = ps[len(ps) // 2]
                ds.append((abs(pr - med) / med, u))
        if not ds:
            continue
        ds.sort()
        d1 = ds[0][0]
        d2 = ds[1][0] if len(ds) > 1 else None
        if not ((d2 is None and d1 <= 0.15) or (d2 is not None and d1 <= 0.12 and d2 >= 0.25)):
            continue
        u = ds[0][1]
        units[u].add(p["id"]); byid[p["id"]] = p
        others = units[u] - {p["id"]}
        g = gid_of.get(next(iter(others)))
        if g is None:
            g = min(units[u]); groups[g] = set(units[u])
        else:
            groups[g].add(p["id"])
        for x in units[u]:
            gid_of[x] = g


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
