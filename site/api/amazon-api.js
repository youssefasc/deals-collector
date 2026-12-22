// جامع أمازون الجديد عن طريق Creators API الرسمي. منفصل تماماً عن الجامع القديم وعن جدول products:
//   api_catalog = بيانات المنتج (اسم/صورة/قسم)   —   api_offer = السعر والتوفر (بيتحدث لوحده)
// ?status=1 حالة عامة من غير أسرار | ?mode=test عينة ومقارنة | ?mode=run لفة جمع (للتشغيلات الحقيقية من GitHub بس)
import { tursoReady, run, write, one } from './_turso.js';
import { creatorsReady, search, getItems, reach } from './_creators.js';
import { fromGitHub } from './_oidc.js';
export const config = { runtime: 'edge' };
const J = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const GAP = 1100;                 // الحد الرسمي في الأول: طلب في الثانية
const DAILY = 8000;               // الحد الرسمي في الأول ٨٦٤٠ في اليوم
const BUDGET = 15000;
// شرط أمازون: أي عرض للسعر لازم يستبعد اللي checked بتاعه أقدم من ٢٤ ساعة

const TABLES = [
  `CREATE TABLE IF NOT EXISTS api_catalog (asin TEXT PRIMARY KEY, title TEXT, brand TEXT, image TEXT, url TEXT, rating REAL, reviews INTEGER, category TEXT, first_seen TEXT, updated TEXT)`,
  `CREATE TABLE IF NOT EXISTS api_offer (asin TEXT PRIMARY KEY, price REAL, list_price REAL, prev_price REAL, discount_pct INTEGER, basis TEXT, in_stock INTEGER,
    availability TEXT, deal_end TEXT, prime_only INTEGER, checked TEXT, changed TEXT)`,
  `CREATE INDEX IF NOT EXISTS ao_checked ON api_offer(checked)`,
];
// كلمات بحث لكل قسم (من غير كتب)
const Q = { Grocery: ['قهوة', 'شاي', 'زيت', 'شوكولاتة', 'مكرونة', 'تونة'], HealthPersonalCare: ['منظف', 'مناديل', 'معجون اسنان', 'مسحوق غسيل', 'فيتامين'],
  Beauty: ['شامبو', 'كريم', 'عطر', 'مكياج', 'مزيل عرق'], Baby: ['حفاضات', 'رضاعة', 'عربة اطفال'], Electronics: ['سماعة', 'موبايل', 'لابتوب', 'شاحن', 'ساعة ذكية', 'شاشة'],
  Home: ['مطبخ', 'خلاط', 'مكنسة', 'مفرش', 'حلة'], HomeImprovement: ['عدة', 'لمبة', 'شنيور'], Fashion: ['حذاء', 'تيشيرت', 'شنطة'], Toys: ['لعبة', 'مكعبات'],
  SportsAndOutdoors: ['رياضة', 'دمبل'], VideoGames: ['بلايستيشن', 'يد تحكم'], OfficeProducts: ['قلم', 'طابعة'], PetSupplies: ['قطط', 'كلاب'], Automotive: ['سيارة'] };
const PLAN = Object.entries(Q).flatMap(([ix, ws]) => ws.map(w => [ix, w]));
const BOOK = /^[0-9]{9}[0-9X]$/;

async function state() {
  const [r] = await one(`SELECT v FROM meta WHERE k='api_collector'`); const v = r ? JSON.parse(r.v) : {};
  const day = new Date().toISOString().slice(0, 10);
  return { q: v.q || 0, page: v.page || 1, day, used: v.day === day ? v.used || 0 : 0, wait: v.wait || 0, fails: v.fails || 0, last: v.last || null, turn: v.turn || 0 };
}
const save = st => run([[`INSERT INTO meta(k,v) VALUES('api_collector',?) ON CONFLICT(k) DO UPDATE SET v=excluded.v`, [JSON.stringify(st)]]]);

export function statements(items, category, now) {
  const st = [];
  for (const x of items) {
    if (!x.asin || BOOK.test(x.asin)) continue;
    if (x.title) st.push([`INSERT INTO api_catalog(asin,title,brand,image,url,rating,reviews,category,first_seen,updated) VALUES(?,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(asin) DO UPDATE SET title=excluded.title, brand=coalesce(excluded.brand,brand), image=coalesce(excluded.image,image), url=coalesce(excluded.url,url),
      rating=coalesce(excluded.rating,rating), reviews=coalesce(excluded.reviews,reviews),
      category=coalesce(category,excluded.category), updated=excluded.updated`, [x.asin, x.title, x.brand, x.image, x.url, x.rating ?? null, x.reviews ?? null, category, now, now]]);
    st.push([`INSERT INTO api_offer(asin,price,list_price,prev_price,discount_pct,basis,in_stock,availability,deal_end,prime_only,checked,changed) VALUES(?,?,?,NULL,?,?,?,?,?,?,?,?)
      ON CONFLICT(asin) DO UPDATE SET prev_price=CASE WHEN excluded.price IS NOT NULL AND price IS NOT NULL AND excluded.price<>price THEN price ELSE prev_price END,
      changed=CASE WHEN excluded.price IS NOT price OR excluded.in_stock IS NOT in_stock THEN excluded.checked ELSE changed END,
      price=excluded.price, list_price=excluded.list_price, discount_pct=excluded.discount_pct, basis=excluded.basis, in_stock=excluded.in_stock,
      availability=excluded.availability, deal_end=excluded.deal_end, prime_only=excluded.prime_only, checked=excluded.checked`,
      [x.asin, x.price, x.list_price, x.discount_pct, x.basis, x.in_stock, x.availability, x.deal_end, x.prime_only, now, now]]);
  }
  return st;
}
const err = e => ({ reason: e.reason || String(e.message || e).slice(0, 80), status: e.status ?? null, message: e.detail || null });

export default async function (req) {
  const q = new URL(req.url).searchParams, mode = q.get('mode');
  if (!mode) {
    const o = { keys: creatorsReady(), db: tursoReady() };
    if (o.db) { const st = await state(); Object.assign(o, { last: st.last, used_today: st.used, fails: st.fails, waiting_sec: Math.max(0, Math.round((st.wait - Date.now()) / 1000)) }); }
    return J(o);
  }
  if (!(await fromGitHub(req, 'orood-amazon'))) return J({ ok: false }, 403);
  if (mode === 'reach') { try { return J({ ok: true, ...(await reach()) }); } catch (e) { return J({ ok: false, ...err(e) }); } }
  if (!creatorsReady() || !tursoReady()) return J({ ok: false, reason: creatorsReady() ? 'no_db' : 'keys_missing' }, 503);

  if (mode === 'test') {          // عينة: بحث، وبعدين نفس المنتجات تاني من getItems، ونقارن. مفيش كتابة في القاعدة
    try {
      const s = await search({ keywords: 'قهوة', searchIndex: 'Grocery' }); await sleep(GAP);
      const g = s.items.length ? await getItems(s.items.map(x => x.asin)) : [];
      const m = new Map(g.map(x => [x.asin, x]));
      const rows = s.items.map(x => ({ asin: x.asin, title: x.title, price: x.price, list: x.list_price, off: x.discount_pct, stock: x.in_stock, same: !!m.get(x.asin) && m.get(x.asin).price === x.price }));
      return J({ ok: true, total: s.total, found: rows.length, rows });
    } catch (e) { return J({ ok: false, ...err(e) }); }
  }

  await run(TABLES);
  const st = await state(), t0 = Date.now();
  if (t0 < st.wait) return J({ ok: true, waiting_sec: Math.round((st.wait - t0) / 1000) });
  let cat = 0, prices = 0, missing = 0, fail = null;
  try {
    while (Date.now() - t0 < BUDGET && st.used < DAILY) {
      const now = new Date().toISOString(); st.turn++;
      // لفة أسعار: أقدم ١٠ منتجات عدّى عليهم ٦ ساعات. ٣ لفات أسعار مقابل كل لفة كتالوج
      const old = st.turn % 4 ? await one(`SELECT asin FROM api_offer WHERE checked < ? ORDER BY checked LIMIT 10`, [new Date(Date.now() - 6 * 3600e3).toISOString()]) : [];
      st.used++;
      if (old.length) {
        const ids = old.map(x => x.asin), got = await getItems(ids), have = new Set(got.map(x => x.asin));
        const gone = ids.filter(a => !have.has(a)).map(asin => ({ asin, price: null, list_price: null, discount_pct: null, basis: null, in_stock: 0, availability: 'NOT_RETURNED', deal_end: null, prime_only: 0 }));
        await write(statements([...got, ...gone], null, now)); prices += got.length; missing += gone.length;
      } else {
        const [ix, w] = PLAN[st.q % PLAN.length];
        const r = await search({ keywords: w, searchIndex: ix, page: st.page });
        await write(statements(r.items, ix, now)); cat += r.items.length;
        if (r.items.length < 10 || st.page >= 10) { st.q = (st.q + 1) % PLAN.length; st.page = 1; } else st.page++;
      }
      st.fails = 0;
      await sleep(GAP);
    }
    if (st.used >= DAILY) st.wait = Date.parse(st.day) + 864e5;
  } catch (e) {
    fail = err(e); st.fails++;
    // مفيش أهلية = نستنى يوم. ضغط (429) = نهدى بالتدريج. نتيجة بحث فاضية = الكلمة اللي بعدها
    if (/NoResults|ResourceNotFound/i.test(fail.reason)) { st.q = (st.q + 1) % PLAN.length; st.page = 1; st.fails = 0; }
    else st.wait = Date.now() + (e.status === 401 || e.status === 403 ? 1440 : Math.min(360, 2 ** st.fails)) * 60e3;
  }
  st.last = { at: new Date().toISOString(), catalog: cat, prices, missing, err: fail };
  await save(st);
  return J({ ok: !fail, ...st.last, used_today: st.used });
}
