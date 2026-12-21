"""بيكتب قاموس البحث في القاعدة (بيشتغل مع المطابقة اليومية، ومن غير أي طلب لأي متجر)."""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from match_job import rpc, TOK
from search_dict import groups
A = [{"brand_en": c, "brand_ar": d} for _, _, c, d, _ in rpc("match_input_meta", {"token": TOK})["aliases"]]
G = groups(A)
print("groups", len(G), "words", rpc("ingest_search_dict", {"token": TOK, "groups": G}))
