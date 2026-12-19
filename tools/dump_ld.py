# قراءة بس: بيطبع بيانات ld+json وعيّنة من HTML للصفحات اللي بتتدّيله
import sys, re, json, urllib.request
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
for u in sys.argv[1:]:
    print("=" * 20, u)
    try:
        h = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA, "Accept-Language": "ar,en"}), timeout=30).read().decode("utf-8", "ignore")
    except Exception as e:
        print("ERR", e); continue
    for m in re.findall(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', h, re.S):
        print("LD:", m.strip()[:1500])
    for pat in [r'data-price-amount="[^"]+"', r'"final_price"[^,]{0,40}', r'class="product-item-link"[^>]*>[^<]{0,80}', r'"barcode"[^,]{0,30}', r'"gtin\d*"[^,]{0,30}', r'"ean"[^,]{0,30}', r'"sku":"?[^,]{0,30}', r'\b(?:62[0-9]{11}|[0-9]{13})\b', r'"price":[^,]{0,20}', r'"special_price"[^,]{0,30}', r'__NEXT_DATA__', r'window\.__[A-Z_]+']:
        f = re.findall(pat, h)
        print(pat, len(f), f[:4])
