"""الطبقة العامة: بتدوّر لكل منتج لسه مالوش شريك في متجر معيّن على أقرب منتج هناك، من غير ما تعتمد على معرفة الماركة
(ماركة مكتوبة عربي في متجر وإنجليزي في التاني، أو مش معروفة). الكلمات النادرة وزنها أعلى."""
import collections, math, re
import matcher as M

VAR = set("""رجال نساء اطفال لايت دايت زيرو كامل نصف خالي قليل صغير كبير جامبو لارج ميجا فاتح غامق وسط حار ساده محوج اصفر احمر اخضر ازرق اسود ابيض
بني وردي بنفسجي سائل بودره جل سبراي رول كريم لوشن سيروم زيت شامبو بلسم ماسك تونر غسول صابون معجون بلاتينيوم ماكس برو بلس دبل تريبل زجاج كانز
مجفف مجمد مدخن مبشور شرائح مكعبات مفروم مثلثات بنتس بانتس كلوت ليلي ليلي غيار عبوه بديل مشوي نيء مقلي ناعم خشن كاجو بيضاء بيضا سوداء حمراء خضراء بسطرمه سجق مشاوي سلامي لافندر ياسمين عود
مسك ورد تركي يوناني باور ليمون توت طبيعي رومي شيدر فيتا بلدي عضوي ديكاف محلي مملح غير بدون سكر طويل قصير عريض رفيع سميك امامي ديب فريش""".split())


# مكياج وصبغات: الدرجة بتفرق ولازم تكون مكتوبة في الاتنين
MAKEUP = re.compile("ميبيلين|مايبيلين|ميبلين|لوريال|سيبال|كونسيلر|اساس|شفاه|ماسكارا|بلاشر|كحل|صبغه|lipstick|foundation|concealer|hair color")


def feats(P, D):
    Q = []
    for p in P:
        t = M.norm(p["title"])
        if re.search("بالوزن|by weight|per kg|كومبو|combo", t):
            continue
        sz = M.size_of(t)
        if not sz and p.get("url"):
            path = re.sub(r"^https?://[^/]+", "", p["url"]).split("?")[0]
            path = re.sub(r"/s/\d+/?$", "", path)
            sz = M.size_of(M.norm(re.sub(r"[-_/]+", " ", path.split("/")[-1])))
        F = {}
        for w in M.toks(M.strip_size(t)):
            x = M.MANUAL_TR.get(w) or M.EN_AR.get(w) or D.tr.get(w, w)
            x = M.SYN.get(x, x)
            if x in M.GENERIC:
                continue
            ks = {x}
            for v in (w, x):
                k = M.skel(v)
                if len(k) >= 3:
                    ks.add("~" + k)
            for g in M.SAME.get(x, ()):
                ks.add("=" + g)
            if len(x) >= 5 and x.endswith("ه"):
                ks.add(x[:-1])
            F[x] = ks
        if "حار" in F and "فلفل" in F:
            del F["فلفل"]
        if sz and sz[0] in "wv":
            sz = ("m",) + tuple(sz[1:])
        Q.append((p, sz, F))
    return Q


def contrast(Q):
    """كلمتين بيفرّقوا بين منتجين في نفس المتجر = مش مرادفات."""
    out, by = set(), collections.defaultdict(list)
    for p, sz, F in Q:
        S = frozenset(F)
        for w in S:
            if len(S) > 1:
                by[(p["store"], sz, S - {w})].append(w)
    for ws in by.values():
        ws = sorted(set(ws))[:60]
        for i, a in enumerate(ws):
            for b in ws[i + 1:]:
                out.add((a, b))
    return out


def plus(Q):
    """كلمة لما بتزيد على نفس الاسم بتعمل منتج تاني في نفس المتجر (برسيل / برسيل لافندر) = كلمة مميزة."""
    have = {(p["store"], sz, frozenset(F)) for p, sz, F in Q}
    return {w for p, sz, F in Q for w in F if len(F) > 1 and (p["store"], sz, frozenset(F) - {w}) in have}


def run(P, D, groups, decisions):
    """يرجع (روابط مؤكدة، أزواج للمراجعة)."""
    Q = feats(P, D)
    con, pl = contrast(Q), plus(Q)
    brw = {w for k in list(D.brands) + list(getattr(D, "learned", {})) for w in k.split() if len(w) >= 3 and w not in M.COMMON}
    st = {p["id"]: p["store"] for p in P}
    gof = {x: g for g, ms in groups.items() for x in ms}
    gst = {g: {st[x] for x in ms} for g, ms in groups.items()}
    df = collections.Counter(k for _, _, F in Q for k in (set().union(*F.values()) if F else ()))
    N = len(Q)
    Ws = [{x: (0.3 if x in M.LOW else 1) * math.log(N / max(df[k] for k in ks)) for x, ks in F.items()} for _, _, F in Q]
    idx = collections.defaultdict(list)
    for i, (_, _, F) in enumerate(Q):
        for k in (set().union(*F.values()) if F else ()):
            idx[k].append(i)
    fl = [{x for x in F if x in M.FLAVORS and x not in M.TYPEW} for _, _, F in Q]
    out = []
    for i, (p, sz, F) in enumerate(Q):
        c = set()
        for ks in F.values():
            for k in ks:
                if len(idx[k]) <= 200:
                    c.update(j for j in idx[k] if j > i)
        for j in c:
            q, s2, F2 = Q[j]
            if p["store"] == q["store"] or (sz and s2 and sz != s2):
                continue
            gi, gj = gof.get(p["id"]), gof.get(q["id"])
            if (gi is not None and q["store"] in gst[gi]) or (gj is not None and p["store"] in gst[gj]):
                continue
            k = tuple(sorted((p["id"], q["id"])))
            if decisions.get(k) is not None:
                continue
            a, b = M.regular(p), M.regular(q)
            both = bool(sz and s2)
            if min(a, b) <= 0 or max(a, b) / min(a, b) > (1.6 if both else 1.25):
                continue
            ma = {x for x, ks in F.items() if any(ks & k2 for k2 in F2.values())}
            mb = {x for x, ks in F2.items() if any(ks & k2 for k2 in F.values())}
            if not ma:
                continue
            tot = sum(Ws[i].values()) + sum(Ws[j].values())
            v = (sum(Ws[i][x] for x in ma) + sum(Ws[j][x] for x in mb)) / tot if tot else 0
            if v < .55:
                continue
            xa, xb = set(F) - ma - M.LOW, set(F2) - mb - M.LOW
            if any(tuple(sorted((x, y))) in con for x in xa for y in xb):
                continue
            flv = not (fl[i] - ma) and not (fl[j] - mb)
            if fl[i] - ma and fl[j] - mb:
                continue
            out.append((round(v, 3), -round(abs(math.log(a / b)), 3), p["id"], q["id"], both, flv, sorted(xa), sorted(xb)))
    out.sort(key=lambda o: (-o[0], -o[1]))
    best = collections.defaultdict(list)
    for o in out:
        best[(o[2], st[o[3]])].append(o)
        best[(o[3], st[o[2]])].append(o)
    auto, rev = [], []
    P_t = {p['id']: M.norm(p['title']) for p in P}
    for o in out:
        v, dp, a, b, both, flv, xa, xb = o
        L1, L2 = best[(a, st[b])], best[(b, st[a])]
        if L1[0] is not o or L2[0] is not o:
            continue
        run2 = max([L[1][0] for L in (L1, L2) if len(L) > 1] or [0])
        num = any(re.search(r"\d", x) for x in xa + xb)
        var = any(x in VAR or x in pl or x in brw for x in xa + xb)
        ok = flv and not MAKEUP.search(P_t[a] + ' ' + P_t[b]) and not num and not var and not (xa and xb) and v - run2 >= .04
        # حجم مكتوب في الاتنين: السعر لحد ×1.6 — من غير حجم: لازم السعر قريب جدا عشان مايبقاش حجم تاني
        if ok and ((both and v >= .72) or (not both and v >= .8 and -dp <= .12)):
            auto.append((v, a, b))
        elif v >= .62:
            rev.append((v, a, b, both, xa, xb))
    return auto, rev
