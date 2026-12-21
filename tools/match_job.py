"""مقارنة الأسعار: بيطابق نفس المنتج بين المتاجر ويكتب النتيجة (مرة في اليوم).
مفيش ولا طلب لأي متجر — الشغل كله على الداتا اللي عندنا."""
import gzip, json, os, sys, time, urllib.request, urllib.error
sys.path.insert(0, os.path.dirname(__file__))
from matcher import Dict, match

URL, KEY, TOK = os.environ["SUPABASE_URL"], os.environ["SUPABASE_KEY"], os.environ["INGEST_TOKEN"]


def rpc(fn, body):
    req = urllib.request.Request(f"{URL}/rest/v1/rpc/{fn}", data=json.dumps(body).encode(),
                                 headers={"apikey": KEY, "Authorization": "Bearer " + KEY, "Content-Type": "application/json"})
    for i in range(3):
        try:
            return json.loads(urllib.request.urlopen(req, timeout=180).read() or "null")
        except urllib.error.HTTPError as e:
            print("rpc err", fn, e.code, e.read()[:300], flush=True); time.sleep(30)
        except Exception as e:
            print("rpc err", fn, e, flush=True); time.sleep(30)
    raise SystemExit(1)


def load():
    inp = rpc("match_input_meta", {"token": TOK})
    rows, after = [], ""
    while True:   # على صفحات عشان مفيش طلب واحد ياخد وقت طويل على القاعدة
        page = rpc("match_input_page", {"token": TOK, "p_after": after, "p_limit": 8000}) or []
        rows += page
        if len(page) < 8000:
            break
        after = page[-1][0]
    P = [{"id": a, "store": b, "title": c, "price": d, "list_price": e, "image": f, "url": g} for a, b, c, d, e, f, g in rows]
    A = [{"id": a, "title_en": b, "brand_en": c, "brand_ar": d, "title": e} for a, b, c, d, e in inp["aliases"]]
    # قرارات المراجعة اليدوية (ملف) + القرارات اللي في القاعدة (أحدث، فليها الأولوية)
    with gzip.open(os.path.join(os.path.dirname(__file__), "reviewed.json.gz")) as f:
        dec = {(a, b): ok for a, b, ok in json.load(f)}
    dec.update({tuple(sorted((a, b))): ok for a, b, ok in inp["decisions"]})
    print("products", len(P), "aliases", len(A), "decisions", len(dec), flush=True)
    if len(P) < 1000 or len(A) < 1000:
        print("داتا قليلة بشكل غريب — مش هنكتب حاجة"); raise SystemExit(1)
    return P, A, dec


if __name__ == "__main__":
    P, A, dec = load()
    D = Dict(A)
    D.learn([p["title"] for p in P])
    groups, review, _ = match(P, D, dec)
    G = [sorted(g) for g in groups.values()]
    json.dump(G, open("/tmp/groups.json", "w"))   # قاموس البحث بيتعلم منها
    R = []   # اللي مش متأكدين منه مايتربطش ومايروحش لحد يراجعه (طلب يوسف: مفيش مراجعات سهلة تتبعتله)
    print("unsure (not linked)", len(review), flush=True)
    print("groups", len(G), "in groups", sum(map(len, G)), "review", len(R), flush=True)
    print("written", rpc("ingest_matches", {"token": TOK, "groups": G, "review": R}))
