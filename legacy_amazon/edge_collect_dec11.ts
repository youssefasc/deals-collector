// ═══════════════════════════════════════════════════════════════════════════
//  جامع «عروض متتفوتش» السحابي — Supabase Edge Function (مجاني، من غير متصفح)
//  pg_cron بينادي الدالة كل دقيقة → بتاخد أقدم متجر مستحق من جدول collect_jobs،
//  تشتغل عليه لحد ~١٠٠ ثانية، وتحفظ مكان وقوفها. لو المتجر فشل بيتأخر تلقائياً
//  (٥ د ← ١٠ ← ٢٠ … لحد ١٢ ساعة) من غير ما يأثر على باقي المتاجر.
//  كل الطلبات HTTP عادية لصفحات/واجهات عامة — من غير أي تمويه أو تخطّي حماية.
// ═══════════════════════════════════════════════════════════════════════════
const SB_URL = Deno.env.get("SUPABASE_URL")!;
const SB_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ||
  (() => { try { return JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}").default; } catch { return ""; } })();
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";
const BUDGET_MS = 100_000;          // وقت الشغل في كل نداء (الحد المجاني ١٥٠ ثانية)
const AMAZON_TAG = "3rodmattfwt4-21";
const AMAZON_NOW_SMID = "A1ZDHAJPXGB6WS";

type Item = Record<string, unknown>;
type Step = { items: Item[]; cursor: any; done: boolean; note?: string };

// ─────────────────────────── أدوات ───────────────────────────
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const jitter = (ms: number) => sleep(ms + Math.random() * 800);

class HttpErr extends Error { constructor(public status: number, msg: string) { super(msg); } }

async function get(url: string, init: RequestInit = {}): Promise<string> {
  const r = await fetch(url, {
    ...init,
    headers: { "User-Agent": UA, "Accept-Language": "ar-EG,ar;q=0.9,en;q=0.8",
               "Accept": "text/html,application/json;q=0.9,*/*;q=0.8", ...(init.headers || {}) },
    signal: AbortSignal.timeout(30_000),
  });
  const t = await r.text();
  if (!r.ok) throw new HttpErr(r.status, `${r.status} ${url.slice(0, 90)}`);
  return t;
}

async function rpc(fn: string, args: unknown) {
  const r = await fetch(`${SB_URL}/rest/v1/rpc/${fn}`, {
    method: "POST", body: JSON.stringify(args),
    headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json" },
  });
  const t = await r.text();
  if (!r.ok) throw new Error(`rpc ${fn} ${r.status}: ${t.slice(0, 200)}`);
  return t ? JSON.parse(t) : null;
}

async function patchJob(store: string, patch: Record<string, unknown>) {
  await fetch(`${SB_URL}/rest/v1/collect_jobs?store=eq.${store}`, {
    method: "PATCH", body: JSON.stringify({ ...patch, updated_at: new Date().toISOString() }),
    headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json", Prefer: "return=minimal" },
  });
}

let _token = "";
async function ingestToken() {
  if (_token) return _token;
  const r = await fetch(`${SB_URL}/rest/v1/collector_state?key=eq.ingest_token&select=value`,
    { headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}` } });
  _token = (await r.json())[0]?.value ?? "";
  return _token;
}

async function ingest(items: Item[]) {
  if (!items.length) return;
  for (let i = 0; i < items.length; i += 100) await rpc("ingest_products", { token: await ingestToken(), items: items.slice(i, i + 100) });
}

const num = (v: unknown): number | null => {
  if (v && typeof v === "object") v = (v as any).amount ?? (v as any).value ?? (v as any).price;
  if (v === null || v === undefined || v === "") return null;
  const n = parseFloat(String(v).replace(/,/g, ""));
  return isNaN(n) ? null : n;
};
const pct = (p: number, was: number | null) => (was && was > p ? Math.round((1 - p / was) * 100) : null);
const unesc = (s: string) => { try { return JSON.parse(`"${s}"`); } catch { return s; } };

function guessCat(t: string): string {
  t = t.toLowerCase();
  const m: [string, string][] = [["تابلت", "tablets"], ["ايباد", "tablets"], ["ipad", "tablets"], ["لابتوب", "laptops"], ["laptop", "laptops"],
    ["شاشة", "tvs"], ["تلفزيون", "tvs"], ["tv", "tvs"], ["ساعة", "smartwatches"], ["watch", "smartwatches"],
    ["سماع", "audio"], ["headphone", "audio"], ["earbud", "audio"], ["سبيكر", "audio"],
    ["جراب", "mobile_acc"], ["شاحن", "mobile_acc"], ["كابل", "mobile_acc"], ["باور بانك", "mobile_acc"], ["cable", "mobile_acc"], ["charger", "mobile_acc"], ["power bank", "mobile_acc"],
    ["موبايل", "mobiles"], ["هاتف", "mobiles"], ["iphone", "mobiles"], ["ايفون", "mobiles"], ["router", "electronics"],
    ["galaxy", "mobiles"], ["جالكسي", "mobiles"], ["بلايستيشن", "gaming"], ["playstation", "gaming"]];
  for (const [k, c] of m) if (t.includes(k)) return c;
  return "electronics";
}

// ─────────────────────────── دريم ٢٠٠٠ (Shopify products.json العامة) ───────────────────────────
async function dream2000(c: any): Promise<Step> {
  const page = c?.page || 1;
  const u = `https://dream2000.com/products.json?limit=250&page=${page}`;
  let body: string;
  try { body = await get(u); }
  catch (e) {   // المتجر قال "استنى" → نستنى شوية ونحاول مرة واحدة بس
    if (!(e instanceof HttpErr) || e.status !== 429) throw e;
    await sleep(20_000); body = await get(u);
  }
  const j = JSON.parse(body);
  const prods = j.products || [];
  const items: Item[] = [];
  for (const p of prods) {
    const vs = p.variants || [];
    const v = vs.find((x: any) => x.available) || vs[0];
    if (!v) continue;
    const price = num(v.price); if (!price) continue;
    let was = num(v.compare_at_price); was = was && was > price ? was : null;
    items.push({ store: "dream2000", pid: String(p.id), title: String(p.title || "").slice(0, 300),
      image: p.images?.[0]?.src || null, url: `https://dream2000.com/products/${p.handle}`,
      price, list_price: was, discount_pct: pct(price, was), category: guessCat(`${p.title} ${p.product_type || ""}`),
      src_category: "dream2000", in_stock: vs.some((x: any) => x.available) });
  }
  await jitter(5000);
  return { items, cursor: { page: page + 1 }, done: prods.length === 0 };
}

// ─────────────────────────── اتصالات e& (JSON العام اللي صفحات المتجر بتطلبه) ───────────────────────────
const ET_SEED = [29, 2, 27, 5, 36, 35, 26];
function etProducts(o: any): any[] {
  if (Array.isArray(o)) {
    if (o.length && typeof o[0] === "object" && o[0] && ["price", "finalPrice", "productPrice", "sku", "originalPrice"].some((k) => k in o[0])) return o;
    for (const x of o) { const r = etProducts(x); if (r.length) return r; }
  } else if (o && typeof o === "object") {
    for (const k of ["products", "productList", "items"]) if (Array.isArray(o[k]) && o[k].length) return o[k];
    for (const v of Object.values(o)) { const r = etProducts(v); if (r.length) return r; }
  }
  return [];
}
async function etisalat(c: any): Promise<Step> {
  c = c?.queue ? c : { queue: [...ET_SEED], done: [], cid: null, page: 0, cat: "" };
  if (c.cid === null) {
    while (c.queue.length && c.done.includes(c.queue[0])) c.queue.shift();
    if (!c.queue.length) return { items: [], cursor: null, done: true };
    c.cid = c.queue.shift(); c.page = 0;
  }
  const j = JSON.parse(await get(`https://eand.com.eg/eshopapi/v1/category/getCategoryWithSubCategories?categoryId=${c.cid}&count=48&page=${c.page}`,
    { headers: { Accept: "application/json" } }));
  const resp = j.response || {};
  if (c.page === 0) {
    c.cat = resp.category?.description?.name || String(c.cid);
    for (const sc of resp.subCategories || resp.children || resp.category?.children || []) if (sc?.id && !c.done.includes(sc.id)) c.queue.push(sc.id);
  }
  const rest = Object.fromEntries(Object.entries(resp).filter(([k]) => k !== "category" && k !== "subCategories"));
  const prods = etProducts(rest);
  const items: Item[] = [];
  for (const p of prods) {
    const d = p.description || {};
    const name = d.name || p.name || p.productName; const pid = p.id || p.sku;
    if (!name || !pid) continue;
    let price: number | null = null;
    for (const k of ["finalPrice", "productSpecialPrice", "specialPrice", "salePrice", "price"]) { price = num(p[k]); if (price) break; }
    if (!price) continue;
    let was: number | null = null;
    for (const k of ["originalPrice", "productPrice", "oldPrice", "listPrice", "price"]) { const v = num(p[k]); if (v && v > price) { was = v; break; } }
    let img = (typeof p.image === "object" ? p.image?.imageUrl : p.image) || (p.images || []).find((x: any) => x?.imageUrl)?.imageUrl || null;
    if (img && img.startsWith("/")) img = "https://www.eand.com.eg" + img;
    const stock = p.available ?? (p.quantity == null ? true : p.quantity > 0);
    items.push({ store: "etisalat", pid: String(pid), title: String(name).slice(0, 300), image: img,
      url: `https://www.eand.com.eg/eshop2/#/product/${encodeURIComponent(String(name).trim().replace(/ /g, "-")).replace(/%2D/g, "-")}?pid=${pid}`,
      price, list_price: was, discount_pct: pct(price, was), category: /mobile|device|5g/i.test(String(c.cat)) && !/watch|tab|ipad/i.test(String(name)) && /gb|ram/i.test(String(name)) ? "mobiles" : guessCat(`${name} ${c.cat}`),
      src_category: String(c.cat), in_stock: !!stock });
  }
  if (prods.length < 48 || !items.length) { c.done.push(c.cid); c.cid = null; } else c.page++;
  await jitter(2500);
  return { items, cursor: c, done: false };
}

// ─────────────────────────── طلبات مارت (بيانات __NEXT_DATA__ في صفحات المتجر) ───────────────────────────
const TAL_BASE = "https://www.talabat.com";
const TAL_VENDOR = "/egypt/grocery/619848/maadi-old-el-nahda-street";
const TAL_AID = "9838";
const TAL_CAT: Record<string, string> = { "beauty": "beauty", "personal-care": "health", "pharma-wellness": "health", "cleaning-laundry": "health",
  "household-essentials": "home", "paper-plastic": "home", "baby-corner": "kids", "electronics": "electronics",
  "stationery-games": "books_office", "pet-care": "other" };
async function talGet(path: string) {
  const h = await get(TAL_BASE + path);
  const m = h.match(/<script id="__NEXT_DATA__"[^>]*>([\s\S]*?)<\/script>/);
  if (!m) throw new Error("talabat: no data");
  const arr: any[] = [];
  const walk = (v: any, d: number) => {
    if (!v || d > 14) return;
    if (Array.isArray(v)) {
      if (v.length && v[0] && typeof v[0] === "object" && v[0].dhVendorId && "price" in v[0]) { arr.push(...v); return; }
      for (const x of v) walk(x, d + 1);
    } else if (typeof v === "object") for (const x of Object.values(v)) walk(x, d + 1);
  };
  walk(JSON.parse(m[1]), 0);
  const esc = TAL_VENDOR.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const links = [...new Set([...h.matchAll(new RegExp(`href="(${esc}/[a-z0-9-]+/[a-z0-9-]+)`, "g"))].map((x) => x[1].split("?")[0]))];
  return { arr, links };
}
async function talabat(c: any): Promise<Step> {
  const depth = TAL_VENDOR.split("/").filter(Boolean).length + 2;
  if (!c?.queue) {
    const { links } = await talGet(`${TAL_VENDOR}?aid=${TAL_AID}`);
    const q = links.filter((l) => l.split("/").filter(Boolean).length === depth);
    if (!q.length) throw new Error("talabat: no categories");
    c = { queue: q, seen: [], sub: null, page: 1 };
  }
  if (!c.sub) {
    while (c.queue.length && c.seen.includes(c.queue[0])) c.queue.shift();
    if (!c.queue.length) return { items: [], cursor: null, done: true };
    c.sub = c.queue.shift(); c.seen.push(c.sub); c.page = 1;
  }
  const { arr, links } = await talGet(`${c.sub}?aid=${TAL_AID}&page=${c.page}`);
  if (c.page === 1) for (const l of links) if (l.split("/").filter(Boolean).length === depth && !c.seen.includes(l) && !c.queue.includes(l)) c.queue.push(l);
  const top = c.sub.split("/").filter(Boolean)[depth - 2];
  const cat = TAL_CAT[top] || "grocery";
  const items: Item[] = [];
  for (const x of arr) {
    const price = num(x.price); if (!x.sku || !price) continue;
    let was = num(x.originalPrice); was = was && was > price ? was : null;
    items.push({ store: "talabat", pid: String(x.sku), title: String(x.title || "").slice(0, 300), image: x.image || null,
      url: `${TAL_BASE}/egypt/talabat-mart/product/${x.slug || "p"}/s/${x.sku}`, price, list_price: was, discount_pct: pct(price, was),
      category: cat, src_category: "talabat", in_stock: x.inStock !== false });
  }
  // طلبات بترجّع آخر صفحة تاني لما نطلب صفحة بعد الآخر، فكنا بنلف ٦٠ صفحة على الفاضي في كل قسم (١٢ مرة أكتر من اللازم).
  // دلوقتي: لو الصفحة دي نفس اللي قبلها (أو مفيهاش جديد) → القسم خلص.
  const sig = items.slice(0, 3).map((x) => x.pid).join(",");
  if (!items.length || c.page >= 60 || sig === c.last) { c.sub = null; c.last = ""; } else { c.last = sig; c.page++; }
  await jitter(2500);
  return { items, cursor: c, done: false };
}

// ─────────────────────────── B.TECH (صفحات الأقسام فيها بيانات المنتجات) ───────────────────────────
const BTECH_MAP: Record<string, string> = { "mobiles-tablets": "mobiles", "laptop-pc": "laptops", "tvs-projectors": "tvs", "electronics": "electronics",
  "large-home-appliances": "appliances", "small-home-appliances": "appliances", "air-conditioners": "appliances", "wearables": "smartwatches",
  "personal-care": "health", "gaming-area": "gaming" };
async function btechLeaves(): Promise<string[]> {
  const x = await get("https://btech.com/sitemap.xml");
  const set = new Set<string>();
  let i = 0;
  while ((i = x.indexOf("<loc>https://btech.com/ar/c/", i)) !== -1) {
    const e = x.indexOf("</loc>", i);
    set.add(x.slice(i + 5 + 17, e)); i = e;
  }
  const all = [...set];
  return all.filter((a) => !all.some((b) => b !== a && b.startsWith(a + "/")));
}
async function btech(c: any): Promise<Step> {
  if (!c?.leaves) c = { leaves: await btechLeaves(), i: 0 };
  if (c.i >= c.leaves.length) return { items: [], cursor: null, done: true };
  const path = c.leaves[c.i++];
  const slug = path.split("/")[3] || "";
  const h = (await get("https://btech.com" + path)).replace(/\\"/g, '"');
  const re = /\{"variant_id":"([^"]+)","product_id":"[^"]*","offer_id":"([^"]*)","sku":"([^"]*)","name":"((?:[^"\\]|\\.)*)"[\s\S]*?"thumbnail_url":"([^"]*)","price":\{"final_price":([\d.]+)[\s\S]*?"base_price":([\d.]+)[\s\S]*?"is_in_stock":(true|false)/g;
  const items: Item[] = []; const seen = new Set<string>(); let m;
  while ((m = re.exec(h))) {
    const price = +m[6]; if (!price || seen.has(m[1])) continue; seen.add(m[1]);
    const was = +m[7] > price ? +m[7] : null;
    items.push({ store: "btech", pid: m[1], title: unesc(m[4]).slice(0, 300), image: m[5] ? `https://media.btech.com/catalogs/${m[5]}` : null,
      url: `https://btech.com/ar/p/${m[1]}?offering_id=${m[2]}`, price, list_price: was, discount_pct: pct(price, was),
      category: BTECH_MAP[slug] || "electronics", src_category: "btech", in_stock: m[8] === "true" });
  }
  await jitter(2000);
  return { items, cursor: c, done: false };
}

// ─────────────────────────── أمازون ناو (نتايج البحث جوه المتجر) ───────────────────────────
const NOW_KW = ["ال", "a", "e", "لبن", "جبن", "زبادي", "زبدة", "بيض", "شاي", "قهوة", "نسكافيه", "سكر", "أرز", "مكرونة", "زيت",
  "سمن", "دقيق", "عدس", "فول", "تونة", "صلصة", "كاتشب", "مايونيز", "عسل", "مربى", "شوكولاتة", "بسكويت", "شيبسي", "مقرمشات",
  "حلويات", "عصير", "مياه", "مشروب", "بيبسي", "كوكاكولا", "مشروب طاقة", "حبوب افطار", "شوفان", "خبز", "توست", "فراخ", "لحم",
  "سجق", "لانشون", "خضار", "فاكهة", "طماطم", "بطاطس", "مجمدات", "ايس كريم", "توابل", "ملح", "خل", "كريمة", "حليب أطفال",
  "حفاضات", "مناديل", "ورق تواليت", "صابون", "شامبو", "معجون اسنان", "فرشاة", "مزيل عرق", "منظف", "مسحوق غسيل", "كلور",
  "سائل اطباق", "معطر", "اكياس", "ألومنيوم", "طعام قطط", "طعام كلاب", "فيتامين", "بنادول", "حفاضة", "بامبرز", "جل", "كريم",
  "لوشن", "شفرات", "فوط", "قطن", "مكسرات", "تمر", "زيتون", "مخلل", "بقوليات", "نودلز", "اندومي", "شوربة", "بهارات"];
const BOOK = /غلاف ورقي|غلاف مقوى|غلاف عادي|غلاف لين|Paperback|Hardcover|Kindle|كيندل|ISBN/i;
const AR = "٠١٢٣٤٥٦٧٨٩";
const amzNum = (s?: string) => {
  if (!s) return null;
  s = s.replace(/[٠-٩]/g, (d) => String(AR.indexOf(d))).replace(/٬/g, ",").replace(/٫/g, ".");
  const v = parseFloat(s.replace(/[^0-9.,]/g, "").replace(/,/g, ""));
  return isNaN(v) ? null : v;
};
// سعر المستعمل من نص الكارت: "EGP 100.04(1 used offer)" أو "100.04 جنيه (1 عرض مستعمل)"
function usedPrice(t: string): number | null {
  t = t.replace(/[٠-٩]/g, (d) => String(AR.indexOf(d))).replace(/٬/g, ",").replace(/٫/g, ".").replace(/\u200f/g, "");
  const m = t.match(/(?:EGP|جنيه)\s*([\d,]+(?:\.\d+)?)\s*\(?\s*\d+\+?\s*(?:used|عرض|عروض)/i) ||
    t.match(/([\d,]+(?:\.\d+)?)\s*(?:جنيه|EGP)\s*\(?\s*\d+\+?\s*(?:used|عرض|عروض)/i);
  const v = m ? parseFloat(m[1].replace(/,/g, "")) : NaN;
  return isNaN(v) ? null : v;
}
function amazonCards(h: string) {
  const parts = h.split('data-component-type="s-search-result"').slice(1);
  const out: any[] = [];
  for (const seg0 of parts) {
    const seg = seg0.slice(0, 25000);
    const asin = (seg.match(/data-asin="([A-Z0-9]{10})"/) || [])[1];
    if (!asin || /puis-sponsored-label-text/.test(seg)) continue;
    const title = (seg.match(/<h2[^>]*aria-label="([^"]+)"/) || seg.match(/<h2[^>]*>[\s\S]*?<span[^>]*>([^<]+)<\/span>/) || [])[1] || "";
    const prices = [...seg.matchAll(/<span class="a-price(?: a-text-price)?"[^>]*>\s*<span class="a-offscreen">([^<]+)<\/span>/g)];
    let price: number | null = null, list: number | null = null;
    for (const p of prices) { if (p[0].includes("a-text-price")) list ??= amzNum(p[1]); else price ??= amzNum(p[1]); }
    const img = (seg.match(/<img[^>]*class="s-image"[^>]*src="([^"]+)"/) || seg.match(/class="s-image"[^>]*?src="([^"]+)"/) || [])[1] || null;
    const text = seg.replace(/<[^>]+>/g, " ");
    out.push({ asin, title: title.replace(/&amp;/g, "&").replace(/&quot;/g, '"').trim(), price, list, img,
      oos: /غير متوفر|Currently unavailable/i.test(text), book: BOOK.test(text), used: usedPrice(text) });
  }
  return { out, hasNext: /s-pagination-next(?![^"]*s-pagination-disabled)/.test(h) && !/s-pagination-next[^"]*s-pagination-disabled/.test(h) };
}
function amazonNowJob(hot: boolean) { return (c: any) => amazonNow(c, hot); }
async function amazonNow(c: any, hot = false): Promise<Step> {
  c = c?.kw !== undefined ? c : { kw: 0, page: 1 };
  if (c.kw >= NOW_KW.length) return { items: [], cursor: null, done: true };
  const h = await get(`https://www.amazon.eg/s?k=${encodeURIComponent(NOW_KW[c.kw])}&i=amazonnow&almBrandId=sAuWWBROaG&language=ar_AE&page=${c.page}`);
  if (/captcha/i.test(h.slice(0, 5000)) && !/s-search-result/.test(h)) throw new HttpErr(503, "amazon captcha page");
  const { out, hasNext } = amazonCards(h);
  const items: Item[] = [];
  for (const x of out) {
    if (x.book || /^[0-9]{9}[0-9X]$/.test(x.asin) || !x.price) continue;
    const img = x.img ? x.img.replace(/\._[^/]*_\./, "._AC_SL500_.") : null;
    items.push({ store: "amazon_now", pid: x.asin, title: x.title.slice(0, 300), image: img,
      url: `https://www.amazon.eg/dp/${x.asin}?smid=${AMAZON_NOW_SMID}&tag=${AMAZON_TAG}`, price: x.price, list_price: x.list,
      discount_pct: pct(x.price, x.list), category: null, src_category: "search", in_stock: !x.oos });
  }
  if (hot || !hasNext || !items.length || c.page >= 20) { c.kw++; c.page = 1; } else c.page++;
  await jitter(hot ? 1500 : 3000);
  return { items, cursor: c, done: false };
}

// ─────────────────────────── أمازون الأساسي (بيتخزن في Turso، مش في القاعدة دي) ───────────────────────────
// نفس طريقة أمازون ناو: صفحات البحث العامة جوه كل قسم. amazon_hot = أول صفحة من كل مصدر (كل ١٠ دقايق)،
// amazon = لفة كاملة على كل الصفحات طول الوقت. المنتجات بتتحط في amazon_inbox، والموقع بيسحبها لـ Turso.
const AMZ_DEAL = "p_n_deal_type%3A26901036031";   // فلتر "كل الخصومات"
const AMZ_SOURCES: [string, string][] = [
  [`rh=n%3A21832868031%2C${AMZ_DEAL}&fs=true`, "phones"], [`rh=n%3A21832872031%2C${AMZ_DEAL}&fs=true`, "computers"],
  [`rh=n%3A21832881031%2C${AMZ_DEAL}&fs=true`, "tvs_node"], [`rh=n%3A21832869031%2C${AMZ_DEAL}&fs=true`, "audio"],
  [`rh=n%3A21832878031%2C${AMZ_DEAL}&fs=true`, "smartwatches"], [`rh=n%3A18020637031%2C${AMZ_DEAL}&fs=true`, "grocery"],
  [`i=grocery&rh=${AMZ_DEAL}`, "grocery"], [`i=hpc&rh=${AMZ_DEAL}`, "health"],
  [`i=baby&rh=${AMZ_DEAL}`, "kids"], [`i=beauty&rh=${AMZ_DEAL}`, "beauty"],
  ...([["18018103031", "electronics"], ["18020638031", "grocery"], ["18021876031", "health"], ["18017989031", "beauty"],
    ["18021934031", "home"], ["18018166031", "fashion"], ["18022561031", "gaming"], ["18017932031", "kids"],
    ["18022504031", "kids"], ["18022447031", "sports"], ["18021991031", "home"], ["18022276031", "books_office"],
    ["18017875031", "auto"], ["18022333031", "other"], ["18019024031", "home"], ["18017808031", "other"],
    ["18022048031", "other"], ["18022219031", "other"], ["18029450031", "other"]] as [string, string][])
    .map(([n, c]) => [`rh=n%3A${n}%2C${AMZ_DEAL}`, c] as [string, string]),
];
const AMZ_ACC = /جراب|كفر|غطاء|حافظة|اسكرينة|واقي|لاصقة|شاحن|كابل|كيبل|حامل|ستاند|سماعة|باور ?بانك|case|cover|protector|charger|cable|holder|stand|adapter|mount|strap|sleeve|bag|حقيبة|شنطة/i;
function amzClassify(cat: string, t: string): string {
  if (cat === "phones") {
    if (AMZ_ACC.test(t)) return "mobile_acc";
    if (/تابلت|تاب |ايباد|آيباد|ipad|tablet|galaxy tab|\bpad\b/i.test(t)) return "tablets";
    if (/موبايل|هاتف|جوال|تليفون|iphone|galaxy|redmi|xiaomi|poco|oppo|realme|vivo|honor|infinix|tecno|nokia|motorola|phone/i.test(t)) return "mobiles";
    return "mobile_acc";
  }
  if (cat === "computers") {
    if (AMZ_ACC.test(t)) return "computer_acc";
    if (/لابتوب|لاب توب|laptop|notebook|macbook|chromebook/i.test(t)) return "laptops";
    if (/تابلت|ايباد|آيباد|ipad|tablet/i.test(t)) return "tablets";
    return "computer_acc";
  }
  if (cat === "tvs_node") return /تلفزيون|تليفزيون|شاشة|\btv\b|television|oled|qled/i.test(t) && !AMZ_ACC.test(t) ? "tvs" : "electronics";
  if (cat === "electronics") return guessCat(t);
  return cat;
}
function amazonMain(hot: boolean) {
  return async (c: any): Promise<Step> => {
    c = c?.s !== undefined ? c : { s: 0, page: 1 };
    if (c.s >= AMZ_SOURCES.length) return { items: [], cursor: null, done: true };
    const [part, cat] = AMZ_SOURCES[c.s];
    const h = await get(`https://www.amazon.eg/s?${part}&language=ar_AE&page=${c.page}`);
    if (/captcha/i.test(h.slice(0, 5000)) && !/s-search-result/.test(h)) throw new HttpErr(503, "amazon captcha page");
    const { out, hasNext } = amazonCards(h);
    const items: Item[] = [];
    for (const x of out) {
      if (x.book || /^[0-9]{9}[0-9X]$/.test(x.asin) || !x.price) continue;
      if (!(x.list && x.list > x.price)) continue;   // أمازون: منتجات العروض بس
      const img = x.img ? x.img.replace(/\._[^/]*_\./, "._AC_SL500_.") : null;
      items.push({ store: "amazon", pid: x.asin, title: x.title.slice(0, 300), image: img,
        url: `https://www.amazon.eg/dp/${x.asin}?tag=${AMAZON_TAG}`, price: x.price, list_price: x.list,
        discount_pct: pct(x.price, x.list), category: amzClassify(cat, x.title), src_category: "search:" + cat, in_stock: !x.oos });
    }
    if (hot || !hasNext || !out.length || c.page >= 100) { c.s++; c.page = 1; } else c.page++;
    await jitter(hot ? 1200 : 2500);
    return { items, cursor: c, done: false };
  };
}
// ─────────────────────────── أمازون مستعمل (صفحات البحث العامة لقسم المستعمل) ───────────────────────────
// أمازون بيوقف التقليب بعد ~١٣ صفحة، فبنقسم بشرائح سعر، وأي شريحة توصل للحد بنقسمها نصين.
const RESALE_NODE = "27972173031";
const RESALE_BANDS = [[0, 50], [50, 100], [100, 200], [200, 400], [400, 800], [800, 1600], [1600, 3200],
  [3200, 6400], [6400, 12800], [12800, 25600], [25600, 2000000]];
async function amazonResale(c: any): Promise<Step> {
  c = c?.bands ? c : { bands: RESALE_BANDS.map((b) => [...b]), page: 1 };
  if (!c.bands.length) return { items: [], cursor: null, done: true };
  const [lo, hi] = c.bands[0];
  const h = await get(`https://www.amazon.eg/s?i=warehouse-deals&bbn=${RESALE_NODE}&rh=n%3A${RESALE_NODE}%2Cp_36%3A${lo * 100}-${hi * 100}&s=price-asc-rank&language=ar_AE&page=${c.page}`);
  if (/captcha/i.test(h.slice(0, 5000)) && !/s-search-result/.test(h)) throw new HttpErr(503, "amazon captcha page");
  const { out, hasNext } = amazonCards(h);
  const items: Item[] = [];
  for (const x of out) {
    if (x.book || /^[0-9]{9}[0-9X]$/.test(x.asin)) continue;
    const price = x.used ?? x.price; if (!price) continue;
    const img = x.img ? x.img.replace(/\._[^/]*_\./, "._AC_SL500_.") : null;
    items.push({ store: "amazon_resale", pid: x.asin, title: x.title.slice(0, 300), image: img,
      url: `https://www.amazon.eg/dp/${x.asin}?aod=1&condition=used&tag=${AMAZON_TAG}`, price, list_price: x.used ? null : x.list,
      discount_pct: x.used ? null : pct(price, x.list), category: guessCat(x.title), src_category: "search", in_stock: !x.oos });
  }
  if (!hasNext || !out.length) { c.bands.shift(); c.page = 1; }
  else if (c.page >= 13) {   // الشريحة وصلت للحد → نقسمها نصين ونبدأ من جديد
    c.bands.shift(); c.page = 1;
    if (hi - lo > 2) { const mid = Math.floor((lo + hi) / 2); c.bands.unshift([lo, mid], [mid, hi]); }
  } else c.page++;
  await jitter(2500);
  return { items, cursor: c, done: false };
}

// منتجات أمازون الأساسي بتروح صندوق مؤقت صغير، والموقع (Vercel) بيسحبها كل دقيقة لقاعدة Turso
async function toInbox(items: Item[]) {
  if (!items.length) return;
  const r = await fetch(`${SB_URL}/rest/v1/amazon_inbox`, {
    method: "POST", body: JSON.stringify([{ items }]),
    headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json", Prefer: "return=minimal" },
  });
  if (!r.ok) throw new Error(`inbox ${r.status}: ${(await r.text()).slice(0, 200)}`);
}

// ─────────────────────────── وي (كتالوج الأجهزة على te.eg — robots بيسمح) ───────────────────────────
const TE = "https://te.eg";
const TE_SEEDS = ["/en/web/guest/personal/devices/mobile-phones", "/en/web/guest/personal/devices/routers",
  "/en/web/guest/personal/devices/5g-devices/mobile", "/en/web/guest/personal/devices/fixed-landline-phones",
  "/en/web/guest/personal/devices/usb-modems", "/en/web/guest/personal/devices/4g-routers", "/en/web/guest/personal/devices/accessories"];
function weCards(h: string) {
  // كل جهاز في كارت class="device_main_container": الاسم في card_title، والسعر في choose-plan-price-quantity
  const out: any[] = []; const seen = new Set<string>();
  for (const card of h.split('class="device_main_container"').slice(1)) {
    const c = card.slice(0, 12000);
    const link = c.match(/href="((?:https:\/\/te\.eg)?\/[^"]*?\/w\/([a-z0-9-]+))"/i);
    if (!link || seen.has(link[2])) continue;
    const nums = [...c.matchAll(/choose-plan-price-quantity">\s*(?:<span>)?\s*([\d,]+(?:\.\d+)?)/g)].map((x) => num(x[1])!).filter((x) => x > 0);
    if (!nums.length) continue;
    seen.add(link[2]);
    const name = ((c.match(/card_title"[^>]*>\s*<div>\s*([^<]+?)\s*<\/div>/) || [])[1] || link[2].replace(/-/g, " ")).trim();
    const img = (c.match(/<img[^>]+src="([^"]+)"/) || [])[1] || null;
    const price = nums.length > 1 ? Math.min(...nums) : nums[0];
    const was = nums.length > 1 && Math.max(...nums) > price ? Math.max(...nums) : null;
    out.push({ slug: link[2], url: (link[1].startsWith("http") ? "" : TE) + link[1], price, was,
      img: img ? (img.startsWith("http") ? img : TE + img) : null, name, oos: /out of stock|غير متوفر|نفذ/i.test(c) });
  }
  return out;
}
async function we(c: any): Promise<Step> {
  c = c?.queue ? c : { queue: [...TE_SEEDS], done: [] };
  while (c.queue.length && c.done.includes(c.queue[0])) c.queue.shift();
  if (!c.queue.length) return { items: [], cursor: null, done: true };
  const path = c.queue.shift(); c.done.push(path);
  const h = await get(TE + path);
  for (const l of [...h.matchAll(/href="(?:https:\/\/te\.eg)?(\/en\/web\/guest\/personal\/devices\/[a-z0-9/-]+)"/g)].map((x) => x[1]))
    if (!c.done.includes(l) && !c.queue.includes(l) && c.done.length + c.queue.length < 40) c.queue.push(l);
  const catname = path.split("/devices/")[1] || "";
  const items: Item[] = weCards(h).map((x) => ({ store: "we", pid: x.slug.slice(0, 120), title: x.name.slice(0, 300), image: x.img, url: x.url,
    price: x.price, list_price: x.was, discount_pct: pct(x.price, x.was),
    category: catname.includes("mobile") ? "mobiles" : guessCat(x.name + (catname.includes("router") ? " router" : "")),
    src_category: "we:" + catname, in_stock: !x.oos }));
  await jitter(3000);
  return { items, cursor: c, done: false };
}


// ─────────────────────────── نون مينتس (صفحات الأقسام العامة — بيانات JSON-LD المنشورة لمحركات البحث) ───────────────────────────
const NM = "https://minutes.noon.com/egypt-ar";
function nmCat(code: string): string {
  const c = code.toLowerCase();
  if (c.includes("mobile") && !c.includes("access")) return "mobiles";
  if (c.includes("laptop")) return "laptops";
  if (c.includes("headphone") || c.includes("speaker")) return "audio";
  if (c.includes("gaming")) return "gaming";
  if (["makeup", "skin", "fragrance", "bath_body", "grooming", "hair", "oral", "feminine", "beauty"].some((k) => c.includes(k))) return "beauty";
  if (["home_improvement", "kitchen", "bath_bedding", "household", "laundry", "tissues", "disposables", "party"].some((k) => c.includes(k))) return "home";
  return "grocery";
}
async function noonMinutes(c: any): Promise<Step> {
  if (!c?.cats) {
    const h = await get(`${NM}/categories/`);
    const cats = [...new Set([...h.matchAll(/href="\/egypt-ar\/category\/([A-Za-z0-9_]+)\//g)].map((x) => x[1]))].sort();
    if (!cats.length) throw new Error("noon minutes: no categories");
    c = { cats, i: 0, page: 1 };
  }
  if (c.i >= c.cats.length) return { items: [], cursor: null, done: true };
  const cat = c.cats[c.i];
  const h = await get(`${NM}/category/${cat}/` + (c.page > 1 ? `?page=${c.page}` : ""));
  const m = h.match(/<script id="catalog-json-ld[^>]*>([\s\S]*?)<\/script>/);
  const els: any[] = m ? (JSON.parse(m[1]).itemListElement || []) : [];
  // التوفر: بعد كل sku في بيانات الصفحة فيه isBuyable (بندور بـ indexOf عشان نوفر وقت المعالج)
  const buy = new Map<string, boolean>();
  let k = 0;
  while ((k = h.indexOf('sku:"Z', k)) !== -1) {
    const e = h.indexOf('"', k + 5); const sku = h.slice(k + 5, e);
    const b = h.indexOf("isBuyable:", e);
    if (b !== -1 && b - e < 4000 && !buy.has(sku)) buy.set(sku, h.slice(b + 10, b + 12) === "!0");
    k = e;
  }
  const nb = +((h.match(/nbPages:(\d+)/) || [])[1] || 1);
  const items: Item[] = [];
  for (const el of els) {
    const it = el.item || {}; const off = it.offers || {};
    const sku = it.sku; const price = num(off.price);
    if (!sku || !price) continue;
    const strike = num(off.priceSpecification?.price);
    const was = strike && strike > price ? strike : null;
    let img = (it.image || [])[0] || null;
    if (img) img = String(img).replace("width=1400", "width=400");
    items.push({ store: "noon_minutes", pid: String(sku), title: String(it.name || "").slice(0, 300), image: img, url: it.url,
      price, list_price: was ?? price, discount_pct: was ? pct(price, was) : 0, in_stock: buy.get(sku) ?? true,
      category: nmCat(cat), src_category: cat });
  }
  if (c.page < nb && items.length) c.page++; else { c.i++; c.page = 1; }
  await jitter(400);
  return { items, cursor: c, done: false };
}

// ─────────────────────────── أورنج (واجهة الكتالوج العامة اللي صفحات المتجر بتطلبها) ───────────────────────────
async function orange(c: any): Promise<Step> {
  const page = c?.page || 1;
  const j = JSON.parse(await get(`https://eshop.orange.eg/api/CatalogAPI/Products/GetFilterProducts?PageNumber=${page}&PageSize=100`,
    { headers: { Accept: "application/json" } }));
  const prods: any[] = j?.Data?.Products || [];
  const items: Item[] = [];
  for (const p of prods) {
    const price = num(p?.CashPrice?.Price?.Amount); if (!p?.Id || !price) continue;
    let was = num(p?.CashPrice?.OldPrice?.Amount); was = was && was > price ? was : null;
    const title = String(p.Name || "").slice(0, 300);
    items.push({ store: "orange", pid: String(p.Id), title, image: p.Images?.[0]?.Url || null,
      url: p.SEName ? (String(p.SEName).startsWith("http") ? p.SEName : "https://eshop.orange.eg/ar/" + p.SEName) : null,
      price, list_price: was, discount_pct: pct(price, was), category: guessCat(title), src_category: "feed:orange",
      in_stock: p.IsAvailableForAddToCart !== false });
  }
  await jitter(4000);
  return { items, cursor: { page: page + 1 }, done: prods.length === 0 || page >= 60 };
}

// ─────────────────────────── كارفور (صفحات الأقسام فيها بيانات المنتجات) ───────────────────────────
const CF = "https://www.carrefouregypt.com";
const CF_SEED = ["FEGY1500000", "FEGY1660100", "FEGY1660500", "FEGY6000000", "FEGY1200000", "FEGY1610000"];
function cfParse(h0: string) {
  const h = h0.replace(/\\"/g, '"');
  const re = /"stock":\{"stockLevelStatus":"(\w+)"\}[^{}]*?"imageUrl":"([^"]*)"[^{}]*?"productId":"(\d+)","productName":"((?:[^"\\]|\\.)*)"[^{}]*?"sellingPrice":([\d.]+),"markedPrice":([\d.]+)[^{}]*?"productUrl":"([^"]*)"/g;
  const out: any[] = []; const seen = new Set<string>(); let m;
  while ((m = re.exec(h))) { if (seen.has(m[3])) continue; seen.add(m[3]);
    out.push({ stock: m[1], img: m[2], id: m[3], name: m[4], price: +m[5], was: +m[6], url: m[7] }); }
  const pg = h.match(/"pagination":\{"pageSize":\d+,"totalPages":(\d+)/);
  const cats = [...new Set([...h.matchAll(/\/mafegy\/ar\/(?:[a-z0-9-]+\/)?c\/(FEGY\d+)/g)].map((x) => x[1]))];
  return { out, pages: pg ? +pg[1] : null, cats };
}
async function carrefour(c: any): Promise<Step> {
  if (!c?.queue) {
    const home = cfParse(await get(`${CF}/mafegy/ar/`));
    c = { queue: [...new Set([...CF_SEED, ...home.cats])], done: [], code: null, pg: 0, pages: 1 };
  }
  if (!c.code) {
    while (c.queue.length && c.done.includes(c.queue[0])) c.queue.shift();
    if (!c.queue.length || c.done.length >= 300) return { items: [], cursor: null, done: true };
    c.code = c.queue.shift(); c.done.push(c.code); c.pg = 0; c.pages = 1;
  }
  const r = cfParse(await get(`${CF}/mafegy/ar/c/${c.code}?currentPage=${c.pg}`));
  if (c.pg === 0) for (const x of r.cats) if (!c.done.includes(x) && !c.queue.includes(x)) c.queue.push(x);
  c.pages = r.pages || c.pages;
  const items: Item[] = r.out.filter((x) => x.price).map((x) => {
    const was = x.was && x.was > x.price ? x.was : null;
    return { store: "carrefour", pid: x.id, title: unesc(x.name).slice(0, 300), image: (x.img || "").split("?")[0] || null,
      url: CF + x.url, price: x.price, list_price: was, discount_pct: pct(x.price, was), category: "grocery",
      src_category: "carrefour:" + c.code, in_stock: x.stock === "inStock" };
  });
  if (!r.out.length || c.pg + 1 >= Math.min(c.pages || 1, 100)) c.code = null; else c.pg++;
  await jitter(2000);
  return { items, cursor: c, done: false };
}

const ADAPTERS: Record<string, (c: any) => Promise<Step>> = {
  dream2000, etisalat, talabat, btech, amazon_now: amazonNowJob(false), amazon_now_hot: amazonNowJob(true), we,
  amazon: amazonMain(false), amazon_hot: amazonMain(true),
  noon_minutes: noonMinutes, orange, carrefour, amazon_resale: amazonResale,
};
// المتاجر اللي صفحاتها كبيرة: وقت أقصر في كل نداء عشان حد المعالج المجاني (٢ ثانية)
const BUDGET: Record<string, number> = { noon_minutes: 60_000, carrefour: 80_000 };
// المتاجر اللي بتطلب نهدى: صفحة واحدة بس في كل نداء، وبعدها نستنى عدد الدقايق ده قبل الصفحة اللي بعدها
const PACE_MIN: Record<string, number> = { dream2000: 3 };

// ─────────────────────────── التشغيل ───────────────────────────
async function runJob(job: any) {
  const t0 = Date.now();
  const fn = ADAPTERS[job.store];
  let cursor = job.cursor, total = 0, passDone = false, steps = 0;
  const passStarted = cursor ? job.pass_started : new Date().toISOString();
  let passItems = cursor ? (job.pass_items || 0) : 0;
  try {
    while (Date.now() - t0 < (BUDGET[job.store] || BUDGET_MS)) {
      const r = await fn(cursor);
      steps++;
      await (job.store === "amazon" || job.store === "amazon_hot" ? toInbox(r.items) : ingest(r.items));
      total += r.items.length; passItems += r.items.length;
      cursor = r.cursor;
      if (r.done) { passDone = true; break; }
      await patchJob(job.store, { cursor, pass_items: passItems, pass_started: passStarted });
      if (PACE_MIN[job.store]) break;
    }
    const now = new Date();
    await patchJob(job.store, passDone
      ? { cursor: null, locked_until: null, fail_count: 0, last_ok: now.toISOString(), pass_items: 0,
          last_pass_items: passItems, last_pass_secs: Math.round((now.getTime() - new Date(passStarted).getTime()) / 1000),
          next_run: new Date(now.getTime() + job.interval_min * 60_000).toISOString(), pass_started: null }
      : { cursor, locked_until: null, fail_count: 0, last_ok: now.toISOString(), pass_items: passItems, pass_started: passStarted,
          next_run: new Date(now.getTime() + (PACE_MIN[job.store] || 0) * 60_000).toISOString() });   // لسه مخلصش اللفة → يكمّل في النداء الجاي
    return { store: job.store, steps, items: total, passDone, ms: Date.now() - t0 };
  } catch (e) {
    const fails = (job.fail_count || 0) + 1;
    const status = e instanceof HttpErr ? e.status : 0;
    // ٤٠٣/٤٢٩ = المتجر بيقول استنى → بنهدى أكتر. باقي الأخطاء: ٥ د ← ١٠ ← ٢٠ … لحد ١٢ ساعة
    const base = status === 403 || status === 429 ? 30 : 5;
    const wait = Math.min(720, base * 2 ** (fails - 1));
    await ingest([]).catch(() => {});
    await patchJob(job.store, { cursor, locked_until: null, fail_count: fails, last_err: String(e).slice(0, 300),
      last_err_at: new Date().toISOString(), pass_items: passItems, pass_started: passStarted,
      next_run: new Date(Date.now() + wait * 60_000).toISOString() });
    return { store: job.store, steps, items: total, error: String(e).slice(0, 200), retry_in_min: wait };
  }
}

Deno.serve(async (req) => {
  const url = new URL(req.url);
  // التشغيل مسموح بس بمفتاح الجامع (pg_cron بيبعته من قاعدة البيانات)
  if ((req.headers.get("x-collector-key") || "") !== await ingestToken())
    return new Response("forbidden", { status: 403 });
  if (url.searchParams.get("peek")) {   // أداة فحص: أول جزء من صفحة
    const h = await get(url.searchParams.get("peek")!);
    const at = Math.max(0, h.indexOf(url.searchParams.get("near") || "") - 1500);
    return new Response(JSON.stringify({ len: h.length, snip: h.slice(at, at + 6000) }), { headers: { "Content-Type": "application/json" } });
  }
  const store = url.searchParams.get("store");
  const jobs = await rpc("claim_collect_job", { p_store: store });
  if (!jobs?.length) return new Response(JSON.stringify({ idle: true }), { headers: { "Content-Type": "application/json" } });
  const res = await runJob(jobs[0]);
  console.log(JSON.stringify(res));
  return new Response(JSON.stringify(res), { headers: { "Content-Type": "application/json" } });
});
