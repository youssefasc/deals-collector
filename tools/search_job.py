"""بيحدّث قاموس البحث كل يوم: المكتوب بالإيد + اللي بيتعلمه لوحده من كل المنتجات اللي عندنا (من غير أي طلب لأي متجر)."""
import json, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from match_job import rpc, TOK, load
from search_dict import groups
from learn_dict import auto_groups
P, A, _ = load()
try:
    G0 = json.load(open("/tmp/groups.json"))
except Exception:
    G0 = [[a, b] for (a, b), ok in _.items() if ok]   # من غير مطابقة اليوم: القرارات المتراجعة كفاية
auto = auto_groups({p["id"]: p["title"] for p in P}, G0, [(a["id"], a["title_en"]) for a in A if a["title_en"]])
G = groups([{"brand_en": a["brand_en"], "brand_ar": a["brand_ar"]} for a in A], auto)
print("auto", len(auto), "groups", len(G))
if len(auto) < 500: raise SystemExit("القاموس طلع صغير بشكل غريب — مش هنكتب")
print("words", rpc("ingest_search_dict", {"token": TOK, "groups": G}))
