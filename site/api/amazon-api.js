// جامع أمازون الجديد عن طريق Creators API الرسمي. منفصل تماماً عن الجامع القديم وعن جدول products:
//   api_catalog = بيانات المنتج (اسم/صورة/قسم)   —   api_offer = السعر والتوفر (بيتحدث لوحده)
// ?status=1 حالة عامة من غير أسرار | ?mode=test عينة ومقارنة | ?mode=run لفة جمع (للتشغيلات الحقيقية من GitHub بس)
import { tursoReady, run, write, one, used } from './_turso.js';
import { creatorsReady, search, getItems, reach, doors } from './_creators.js';
import { PLAN, DEPTS, first, next, request, classify, isBook } from './_amzplan.js';
import { EXTRA_TABLES, couponRows } from './_amzextras.js';
import { fromGitHub } from './_oidc.js';
import { link, linkStatus } from './_amzlink.js';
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
    availability TEXT, deal_end TEXT, deal_badge TEXT, prime_only INTEGER, checked TEXT, changed TEXT)`,
  `CREATE INDEX IF NOT EXISTS ao_checked ON api_offer(checked)`,
  `CREATE TABLE IF NOT EXISTS api_history (asin TEXT NOT NULL, price REAL NOT NULL, at TEXT NOT NULL)`,
  `CREATE INDEX IF NOT EXISTS ah_asin ON api_history(asin, at)`,
  // الأسعار الصالحة للعرض بس: متأكدة خلال ٢٤ ساعة (شرط أمازون) + أقل سعر سجلناه
  `CREATE VIEW IF NOT EXISTS api_live AS SELECT c.*, o.price, o.list_price, o.prev_price, o.discount_pct, o.in_stock, o.availability, o.deal_end, o.deal_badge, o.checked,
    (SELECT min(price) FROM api_history h WHERE h.asin=c.asin) low_price FROM api_catalog c JOIN api_offer o USING(asin)
    WHERE o.checked > strftime('%Y-%m-%dT%H:%M:%fZ','now','-1 day')`,
];
const HOT_EVERY = 30 * 60e3;     // أول صفحة عروض من كل قسم كل نص ساعة (زي hot_loop القديم)
async function state() {
  const [r] = await one(`SELECT v FROM meta WHERE k='api_collector'`); const v = r ? JSON.parse(r.v) : {};
  const day = new Date().toISOString().slice(0, 10);
  return { cur: v.cur || first(), hot: v.hot || { i: null, next: 0 }, laps: v.laps || 0, day, used: v.day === day ? v.used || 0 : 0, wait: v.wait || 0, fails: v.fails || 0, last: v.last || null, turn: v.turn || 0 };
}
const save = st => run([[`INSERT INTO meta(k,v) VALUES('api_collector',?) ON CONFLICT(k) DO UPDATE SET v=excluded.v`, [JSON.stringify(st)]]]);

export function statements(items, category, now) {
  const st = [];
  for (const x of items) {
    if (!x.asin || isBook(x)) continue;
    if (x.price) st.push([`INSERT INTO api_history(asin,price,at) SELECT ?,?,? WHERE coalesce((SELECT price FROM api_offer WHERE asin=?),-1) <> ?`, [x.asin, x.price, now, x.asin, x.price]]);
    if (x.title) st.push([`INSERT INTO api_catalog(asin,title,brand,image,url,rating,reviews,category,first_seen,updated) VALUES(?,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(asin) DO UPDATE SET title=excluded.title, brand=coalesce(excluded.brand,brand), image=coalesce(excluded.image,image), url=coalesce(excluded.url,url),
      rating=coalesce(excluded.rating,rating), reviews=coalesce(excluded.reviews,reviews),
      category=coalesce(category,excluded.category), updated=excluded.updated
      WHERE title IS NOT excluded.title OR image IS NOT coalesce(excluded.image,image) OR rating IS NOT coalesce(excluded.rating,rating) OR reviews IS NOT coalesce(excluded.reviews,reviews) OR (category IS NULL AND excluded.category IS NOT NULL)`, [x.asin, x.title, x.brand ?? null, x.image, x.url, x.rating ?? null, x.reviews ?? null, category && classify(category, x.title), now, now]]);
    st.push([`INSERT INTO api_offer(asin,price,list_price,prev_price,discount_pct,basis,in_stock,availability,deal_end,deal_badge,prime_only,checked,changed) VALUES(?,?,?,NULL,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(asin) DO UPDATE SET prev_price=CASE WHEN excluded.price IS NOT NULL AND price IS NOT NULL AND excluded.price<>price THEN price ELSE prev_price END,
      changed=CASE WHEN excluded.price IS NOT price OR excluded.in_stock IS NOT in_stock THEN excluded.checked ELSE changed END,
      price=excluded.price, list_price=excluded.list_price, discount_pct=excluded.discount_pct, basis=excluded.basis, in_stock=excluded.in_stock,
      availability=excluded.availability, deal_end=excluded.deal_end, deal_badge=excluded.deal_badge, prime_only=excluded.prime_only, checked=excluded.checked`,
      [x.asin, x.price, x.list_price, x.discount_pct, x.basis ?? null, x.in_stock, x.availability, x.deal_end ?? null, x.deal_badge ?? null, x.prime_only ?? null, now, now]]);
  }
  // الطلب على المنتج (كام واحد اشتراه الشهر اللي فات) والعروض الإضافية: للبوت بس، ومن غير أي لمس لجدول products
  for (const x of items) {
    if (!x.asin || x.bought === undefined) continue;
    const v = [x.bought || 0, x.promo || null, x.ctext || null];
    st.push(v[0] || v[1] || v[2]
      ? [`INSERT INTO api_demand(asin,bought,promo,ctext,at) VALUES(?,?,?,?,?) ON CONFLICT(asin) DO UPDATE SET bought=excluded.bought, promo=excluded.promo, ctext=excluded.ctext, at=excluded.at
          WHERE bought IS NOT excluded.bought OR promo IS NOT excluded.promo OR (ctext IS NULL) <> (excluded.ctext IS NULL)`, [x.asin, ...v, now]]
      : [`DELETE FROM api_demand WHERE asin=?`, [x.asin]]);
  }
  return st.concat(couponRows(items, now));
}
// الجامع الهادي (amazon_browse/collect.py): بيبعت صفحة صفحة، وإحنا بنحفظ ونسجل وصل لفين. مفيش مفاتيح ومفيش كتابة في products
const BK = 'browse_collector', B0 = { cur: { d: 0, b: 0, p: 1 }, laps: 0, pages: 0, reads: 0, refusals: 0, wait: 0, paused: false, reason: null, started: null, last: null };
const bstate = async () => { const [r] = await one(`SELECT v FROM meta WHERE k=?`, [BK]); return { ...B0, ...(r ? JSON.parse(r.v) : {}) }; };
const bsave = st => run([[`INSERT INTO meta(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v`, [BK, JSON.stringify(st)]]]);
const REST2 = 3 * 36e5;           // رفضين ورا بعض أو أكتر: كان بيقف خالص، دلوقتي ٣ ساعات راحة ويجرب لوحده (طلب يوسف ٢ يناير). منع robots.txt لسه وقوف كامل
const REST = 6 * 36e5;            // راحة جامع أمازون بعد الرفض: ٦ ساعات (طلب يوسف، كانت ٢٤)
// حد Turso المجاني: ١٠ مليون كتابة في الشهر. بنعد الفعلي، ولو قربنا الجامع يقف لوحده لحد أول الشهر (طلب يوسف ٢٩ ديسمبر) عشان القاعدة متتقفلش
const LIMIT = 10e6, STOP = 9.4e6, BEFORE = { '2026-12': 8e6 };   // BEFORE: تقدير اللي اتكتب قبل ما العدّاد يشتغل
const month = () => new Date().toISOString().slice(0, 7);
const wrOf = st => st.wr && st.wr.m === month() ? st.wr : { m: month(), w: 0, days: {} };
const total = wr => wr.w + (BEFORE[wr.m] || 0);
const untilNext = () => { const d = new Date(); return Math.ceil((Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 1, 0, 10) - d) / 1000); };
function meter(st) {
  const wr = wrOf(st), w = used.w + 1, d = new Date().toISOString().slice(8, 10); used.w = 0;   // +١ = حفظ الحالة نفسها
  wr.r = (wr.r || 0) + used.r; used.r = 0;   // القراية بتاعة الجامع نفسه (قراية البوت بتتعد في bot-picks?info=1)
  wr.w += w; wr.days[d] = (wr.days[d] || 0) + w; st.wr = wr;
}
async function browse(b) {
  const st = await bstate(), now = new Date().toISOString();
  if (b.hello) {
    // تشغيل بطلب يوسف: لو واقف بعد رفضين نفك الوقوف بس، والراحة بتكمل لآخرها (ولو اترفض تاني يقف تاني). لو مش واقف نلغي باقي الراحة
    if (b.resume === true && st.paused && st.reason !== 'robots.txt') { st.paused = false; await bsave(st); }
    else if (b.resume === true && !st.paused && st.wait > Date.now()) { st.wait = 0; await bsave(st); }
    if (st.refusals && st.wait > Date.parse(st.last) + REST) { st.wait = Date.parse(st.last) + REST; await bsave(st); }
    await run([...TABLES.filter(t => !t.includes('ao_checked')), ...EXTRA_TABLES]);
    // مرة واحدة: أقسام اتسجلت الصبح من أسماء غلط (kitchen = كل العروض) — نفضيها وتتملي صح مع القراية الجاية
    if (b.v === 3 && st.cur?.v !== 3) await run([[`UPDATE api_catalog SET category=NULL WHERE first_seen>'2026-12-24T07:13' AND category NOT IN ('electronics','health','beauty','grocery')`, []]]);
    const full = total(wrOf(st)) >= STOP;
    return { ...st, depts: DEPTS.map(d => [d[0], d[2]]), reason: full ? 'turso_limit' : st.reason, waiting_sec: Math.max(0, Math.round((st.wait - Date.now()) / 1000), full ? untilNext() : 0) };
  }
  if (b.refused) {                // أول رفض: ٦ ساعات راحة. رفض تاني ورا بعض: ٣ ساعات ويجرب لوحده
    st.refusals++; st.reason = String(b.refused).slice(0, 60); st.wait = Date.now() + (st.refusals > 1 ? REST2 : REST); st.paused = b.refused === 'robots.txt';
    await bsave({ ...st, last: now }); return { refusals: st.refusals, paused: st.paused };
  }
  if (total(wrOf(st)) >= STOP) return { stop: 'turso_limit', pages: st.pages, reads: st.reads };
  const items = (Array.isArray(b.items) ? b.items : []).slice(0, 80).filter(x => /^[A-Z0-9]{10}$/.test(x.asin || ''));
  if (items.length) await write(statements(items, b.cat, now));
  try { await link(items, b.cat, st); st.link_err = null; } catch (e) { st.link_err = now + ' ' + String(e.message).slice(0, 120); }   // الربط لو وقع ميوقفش الجمع
  const { lap, ...cur } = b.cur;
  Object.assign(st, { cur, laps: st.laps + (lap ? 1 : 0), pages: st.pages + 1, reads: st.reads + items.length, started: st.started || now, last: now });
  if (items.length) { st.refusals = 0; st.reason = null; }
  meter(st); await bsave(st);
  return { pages: st.pages, reads: st.reads, writes: st.wr.w };
}
const err = e => ({ reason: e.reason || String(e.message || e).slice(0, 80), status: e.status ?? null, message: e.detail || null });

export default async function (req) {
  const q = new URL(req.url).searchParams, mode = q.get('mode');
  if (!mode) {
    const o = { keys: creatorsReady(), db: tursoReady() };
    if (o.db) { const st = await state(); Object.assign(o, { last: st.last, used_today: st.used, cursor: st.cur, laps: st.laps, plan: PLAN.length, fails: st.fails, waiting_sec: Math.max(0, Math.round((st.wait - Date.now()) / 1000)) }); }
    if (o.db && q.get('browse')) {
      o.browse = await bstate(); { const wr = wrOf(o.browse); o.writes = { month: wr.m, counted: wr.w, read_by_collector: wr.r || 0, total: total(wr), limit: LIMIT, stop_at: STOP, days: wr.days }; } o.linked = await linkStatus().catch(e => String(e.message).slice(0, 120));
      if (!q.get('full')) return J(o);      // اللي تحت بيقرا القاعدة كلها (~نص مليون صف)، فبطلب صريح بس
      const [c] = await one(`SELECT count(*) products, sum(o.discount_pct>0) discounted, sum(o.discount_pct IS NULL) no_discount, sum(o.in_stock=0) out_of_stock, sum(c.rating IS NOT NULL) rated, sum(c.reviews IS NOT NULL) reviewed,
        sum(o.prev_price IS NOT NULL) price_changed, sum(c.image IS NULL) no_image, min(o.checked) oldest, max(o.checked) newest FROM api_offer o JOIN api_catalog c USING(asin)`).catch(() => [null]);
      o.saved = c; if (c) { o.by_cat = await one(`SELECT category, count(*) n FROM api_catalog GROUP BY 1 ORDER BY 2 DESC`); o.coupons = (await one(`SELECT count(*) n FROM api_coupons`))[0].n;
        o.sample = await one(`SELECT c.asin, c.title, o.price, o.list_price, o.discount_pct, o.in_stock, c.rating, c.reviews, o.checked FROM api_offer o JOIN api_catalog c USING(asin) ORDER BY o.checked DESC LIMIT 12`); }
    }
    return J(o);
  }
  if (!(await fromGitHub(req, 'orood-amazon'))) return J({ ok: false }, 403);
  if (mode === 'browse') { if (!tursoReady()) return J({ ok: false }, 503); try { return J(await browse(await req.json())); } catch (e) { return J({ ok: false, err: String(e.message).slice(0, 160) }, 500); } }
  if (mode === 'reach') { try { return J({ ok: true, ...(await reach()) }); } catch (e) { return J({ ok: false, ...err(e) }); } }
  if (!creatorsReady() || !tursoReady()) return J({ ok: false, reason: creatorsReady() ? 'no_db' : 'keys_missing' }, 503);

  if (mode === 'access') return J({ ok: true, doors: await doors() });
  if (mode === 'test') {          // عينة: بحث، وبعدين نفس المنتجات تاني من getItems، ونقارن. مفيش كتابة في القاعدة
    try {
      const s = await search({ keywords: 'قهوة', searchIndex: 'Grocery' }); await sleep(GAP);
      const g = s.items.length ? await getItems(s.items.map(x => x.asin)) : [];
      const m = new Map(g.map(x => [x.asin, x]));
      const rows = s.items.map(x => ({ asin: x.asin, title: x.title, price: x.price, list: x.list_price, off: x.discount_pct, stock: x.in_stock, same: !!m.get(x.asin) && m.get(x.asin).price === x.price }));
      return J({ ok: true, total: s.total, found: rows.length, rows });
    } catch (e) { return J({ ok: false, ...err(e) }); }
  }

  await run([...TABLES, ...EXTRA_TABLES]);
  const st = await state(), t0 = Date.now();
  if (t0 < st.wait) return J({ ok: true, waiting_sec: Math.round((st.wait - t0) / 1000) });
  let cat = 0, hot = 0, prices = 0, missing = 0, fail = null;
  try {
    while (Date.now() - t0 < BUDGET && st.used < DAILY) {
      const now = new Date().toISOString(); st.turn++;
      // لفة أسعار: أقدم ١٠ منتجات عدّى عليهم ٦ ساعات. ٣ لفات أسعار مقابل كل لفة كتالوج
      const old = st.turn % 4 ? await one(`SELECT asin FROM api_offer WHERE checked < ? ORDER BY checked LIMIT 10`, [new Date(Date.now() - 6 * 3600e3).toISOString()]) : [];
      st.used++;
      if (st.hot.i !== null || Date.now() >= st.hot.next) {
        const i = st.hot.i ?? 0, [node, index, c, words] = DEPTS[i];
        const r = await search({ keywords: words[st.laps % words.length], searchIndex: index, browseNodeId: node, minSaving: 10 });
        await write(statements(r.items, c, now)); hot += r.items.length;
        st.hot = i + 1 < DEPTS.length ? { i: i + 1, next: 0 } : { i: null, next: Date.now() + HOT_EVERY };
      } else if (old.length) {
        const ids = old.map(x => x.asin), got = await getItems(ids), have = new Set(got.map(x => x.asin));
        const gone = ids.filter(a => !have.has(a)).map(asin => ({ asin, price: null, list_price: null, discount_pct: null, basis: null, in_stock: 0, availability: 'NOT_RETURNED', deal_end: null, prime_only: 0 }));
        await write(statements([...got, ...gone], null, now)); prices += got.length; missing += gone.length;
      } else {
        const { cat: c, q } = request(st.cur), r = await search(q);
        await write(statements(r.items, c, now)); cat += r.items.length;
        st.cur = next(st.cur, r.items.length, r.total); if (st.cur.lap) { st.laps++; delete st.cur.lap; }
      }
      st.fails = 0;
      await sleep(GAP);
    }
    if (st.used >= DAILY) st.wait = Date.parse(st.day) + 864e5;
  } catch (e) {
    fail = err(e); st.fails++;
    // مفيش أهلية = نستنى يوم. ضغط (429) = نهدى بالتدريج. نتيجة بحث فاضية = الكلمة اللي بعدها
    if (/NoResults|ResourceNotFound/i.test(fail.reason)) { if (st.hot.i !== null) st.hot.i = st.hot.i + 1 < DEPTS.length ? st.hot.i + 1 : null; else st.cur = next(st.cur, 0, 0); st.fails = 0; }
    else st.wait = Date.now() + (e.status === 401 || e.status === 403 ? 1440 : Math.max((e.retryAfter || 0) / 60, Math.min(360, 2 ** st.fails))) * 60e3;
  }
  st.last = { at: new Date().toISOString(), catalog: cat, hot, prices, missing, err: fail };
  await save(st);
  return J({ ok: !fail, ...st.last, used_today: st.used });
}
