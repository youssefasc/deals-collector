# أدوات خارجية (منسوخة ومثبّتة على نسخة معينة)

| الأداة | النسخة (commit) | الترخيص |
|---|---|---|
| belalhazem511/Ecommerce-Scrapping-Egypt-2026 | b3ad39f | MIT |
| alibadawi25/carrefour-scraper | 9a9793d | MIT |
| ahmedoshelmy/egypt-price-scraper | d131cb9 | MIT |
| apify/crawlee-python | 1.11.8 (vendor/requirements.txt) | Apache-2.0 |

## الأمان
- الكود اتفحص: بيكلم مواقع المتاجر بس. مفيش إرسال بيانات لأي جهة تالتة، ولا webhooks، ولا تليمتري.
- الكود منسوخ هنا ومش بيتحدث لوحده من الريبو الأصلي، فمحدش يقدر يغيّره من بره.
- أي workflow بيشغّل كود من هنا مش بياخد أي secrets (لا INGEST_TOKEN ولا غيره). النتايج بتطلع ملفات، والجامع بتاعنا هو اللي بيرفعها.
