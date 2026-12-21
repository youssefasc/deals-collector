"""بيتعلم أسامي نفس الحاجة (عربي/إنجليزي/طريقة كتابة تانية) لوحده من منتجاتنا:
  - نفس المنتج متسجل بالعربي والإنجليزي (بريد فاست + المنتجات المتطابقة بين المتاجر)
  - الكلمة اللي بتتبدل بكلمة تانية في نفس المنتج عند متجر تاني (شيكولاته/شوكولاته)"""
import re, collections
from matcher import norm, SIZE_RE, lev, skel

STOP = set("و من مع في علي عن او and the of in for with x a by عدد to on".split())
EN = re.compile(r"[a-z]"); AR = re.compile(r"[\u0621-\u064a]")


def toks(t):
    s = SIZE_RE.sub(" ", norm(t).translate(str.maketrans("ڤچگپیک", "فجكبيك")))
    out = []
    for x in re.split(r"[^a-z0-9\u0621-\u064a]+", s.replace("'", "")):
        if not x or x in STOP or x.isdigit():
            continue
        if x.startswith("بال") and len(x) > 5: x = x[3:]
        elif x.startswith("وال") and len(x) > 5: x = x[3:]
        elif x.startswith("لل") and len(x) > 4: x = x[2:]
        elif x.startswith("ال") and len(x) > 4: x = x[2:]
        if x.endswith("اء") and len(x) >= 5: x = x[:-1]
        out.append(x)
    return out


def ibm1(pairs, it=6):
    """احتمال إن كلمة b هي ترجمة a"""
    t = collections.defaultdict(lambda: 1.0)
    for _ in range(it):
        c, tot = collections.defaultdict(float), collections.defaultdict(float)
        for A, B in pairs:
            for b in B:
                z = sum(t[(a, b)] for a in A) + 1e-3
                for a in A:
                    p = t[(a, b)] / z; c[(a, b)] += p; tot[a] += p
        t = collections.defaultdict(float, {(a, b): v / tot[a] for (a, b), v in c.items() if v / tot[a] > 0.01})
    return t


def learn(titles, groups, aliases):
    """titles: {id: title} ، groups: قوايم ids لنفس المنتج ، aliases: [(id, title_en)]"""
    pairs, subs = [], collections.Counter()
    def add(a, b):
        A, B = toks(a), toks(b)
        e, r = [x for x in A if EN.search(x)], [x for x in B if AR.search(x)]
        if len(e) >= 1 and len(r) >= 1 and len(e) >= 0.6 * len(A) and len(r) >= 0.6 * len(B):
            pairs.append((sorted(set(e)), sorted(set(r))))
    for i, en in aliases:
        if i in titles: add(en, titles[i])
    for g in groups:
        g = [i for i in g if i in titles]
        for i in range(len(g)):
            for j in range(len(g)):
                if i == j: continue
                add(titles[g[i]], titles[g[j]])
                if i < j:
                    A, B = set(toks(titles[g[i]])), set(toks(titles[g[j]]))
                    x, y = A - B, B - A
                    if len(x) == 1 and len(y) == 1 and len(A & B) >= 1:
                        a, b = sorted((x.pop(), y.pop())); subs[(a, b)] += 1
    f, r = ibm1(pairs), ibm1([(b, a) for a, b in pairs])
    n, m = collections.Counter(), collections.Counter()
    co = collections.Counter()
    for A, B in pairs:
        n.update(A); m.update(B)
        for a in A:
            for b in B: co[(a, b)] += 1
    out = {}
    for (a, b), p in f.items():
        q, c = r.get((b, a), 0), co[(a, b)]
        if len(a) < 2 or len(b) < 2: continue
        # لازم الاتنين يرشحوا بعض، وتظهر مع بعض في أغلب المرات
        if c >= 3 and p >= 0.35 and q >= 0.35 and c / min(n[a], m[b]) >= 0.6 or \
           c >= 5 and max(p, q) >= 0.6 and min(p, q) >= 0.12 and c / min(n[a], m[b]) >= 0.7 or \
           c == 2 and p >= 0.6 and q >= 0.6 and n[a] == 2 and m[b] == 2:
            out[(a, b)] = c
    same = {}
    for (a, b), c in subs.items():
        if min(len(a), len(b)) < 3: continue
        both_ar, both_en = bool(AR.search(a) and AR.search(b)), bool(EN.search(a) and EN.search(b))
        if both_ar or both_en:
            d = lev(a, b)
            if (c >= 1 and d <= max(1, max(len(a), len(b)) // 3) and min(len(a), len(b)) >= 4 and a[0] == b[0]) :
                same[(a, b)] = c
    return pairs, out, same


NEVER = set("edt edp no al el size him her land tac kitkat reallygood lip la me my ms now one two co de du le du land day fan can max min pack box pc pcs cm mm kg gm".split())
BAD_AR = {("مستورد", "مسترد"), ("مستورد", "مستورده"), ("جلوتين", "جيلاتين"), ("فيكتوريا", "فيكتوري"), ("حلقات", "حلاقات"), ("تشكيله", "تشكيل"), ("شماعات", "شمعات")}
BAD_PAIR = {("كوكي", "كوكيز"), ("كريم", "كريمه"), ("رمان", "رومان"), ("حليب", "حليبي"), ("سناك", "سناكس")}


def phon(a, b):
    x, y = skel(a), skel(b)
    return len(x) >= 2 and len(y) >= 2 and (x == y or (min(len(x), len(y)) >= 3 and lev(x, y) <= 1))


def refine(out, same):
    """بيشيل الربط الغلط: كلمة ليها نطق مطابق (abu=ابو) متتربطش بجارتها (abu=عوف)"""
    P = {k for k in out if phon(*k)}
    pa, pb = {a for a, _ in P}, {b for _, b in P}
    keep = {}
    for (a, b), c in out.items():
        if a in NEVER or b in ("ابو", "دو") and a != "abu": continue
        if (a, b) in P: keep[(a, b)] = c
        elif a not in pa and b not in pb and c >= 8 and len(a) >= 3: keep[(a, b)] = c
    return keep, {k: c for k, c in same.items() if k not in BAD_PAIR}


def spelling(titles, linked):
    """كلمات نفس الحروف الساكنة = طرق كتابة لنفس الكلمة (نسكافيه/نيسكافيه)، وكمان الإنجليزي اللي نطقه مطابق لكلمة عربي عندنا"""
    n = collections.Counter(x for t in titles.values() for x in set(toks(t)))
    g = collections.defaultdict(list)
    for w in n:
        if AR.search(w) and not re.search(r"[0-9]", w) and len(w) >= 5 and w[0] not in "بو":
            k = re.sub("[اويه]", "", w[1:-1]) ; k = w[0] + k + (w[-1] if w[-1] not in "اويه" else "")
            if len(k) >= 4: g[k].append(w)
    ar = []
    for v in g.values():
        v.sort(key=lambda w: -n[w]); h = v[0]
        ok = [w for w in v[1:] if lev(h, w) <= (1 if len(h) < 8 else 2) and (h, w) not in BAD_AR and (w, h) not in BAD_AR]
        if ok and n[h] >= 3: ar.append([h, *ok[:8]])
    sk = collections.defaultdict(list)
    for w in n:
        if AR.search(w) and len(w) >= 4 and n[w] >= 2: sk[skel(w)].append(w)
    en = []
    for w in n:
        if EN.search(w) and w.isalpha() and len(w) >= 5 and n[w] >= 2 and w not in linked:
            k = skel(w)
            if len(k) >= 4 and k in sk and len(sk[k]) <= 4: en.append([w, *sorted(sk[k], key=lambda x: -n[x])[:3]])
    return ar, en, n


def auto_groups(titles, groups, aliases):
    _, out, same = learn(titles, groups, aliases)
    out, same = refine(out, same)
    ar, _, _ = spelling(titles, set())
    return [list(k) for k in out] + [list(k) for k in same] + ar
