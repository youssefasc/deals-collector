// اختيار عروض القناة: الأكتر شراء الشهر اللي فات، وبعده الأكتر تقييمات. للبوت بس، ومبيغيرش أي حاجة في ترتيب الموقع أو التطبيق.
// القايمة كلها بتتجهز مرة كل نص ساعة وتتحفظ مقسمة أقسام في جدول meta، وكل طلب من البوت بيقرا الأقسام اللي عايزها بس (كام صف بدل ~١٠٠ ألف) — حد القراية المجاني في Turso
import { run, one, tursoReady, used } from './_turso.js';
import { isJunk } from './_amzlink.js';
import { EXTRA_TABLES } from './_amzextras.js';
export const config = { runtime: 'edge' };
const J = (o, s, age) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': age ? `public, s-maxage=${age}, stale-while-revalidate=300` : 'no-store' } });
const EVERY = 30 * 60e3, INFO = 'picks_info', PRE = 'picks:';
const F = `c.asin, c.title, c.image, c.category, c.rating, coalesce(c.reviews,0) reviews, coalesce(d.bought,0) bought, d.promo, d.ctext`;
const PUT = `INSERT INTO meta(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v`;
const top = (a, b) => b.bought - a.bought || b.reviews - a.reviews;

async function build(prev) {
  const now = Date.now(), r0 = used.r, cut = new Date(now - 864e5).toISOString();
  // قفل بسيط: لو طلبين جم مع بعض، واحد بس اللي يجهز
  await run([...EXTRA_TABLES, `CREATE INDEX IF NOT EXISTS ad_extra ON api_demand(asin) WHERE promo IS NOT NULL OR ctext IS NOT NULL`, [PUT, [INFO, JSON.stringify({ ...prev, busy: now })]]]);
  const [offers, deals] = await run([
    // عروض إضافية (كوبون / اشتري واحصل على) حتى لو من غير خصم مكتوب
    [`SELECT ${F}, c.category cat, o.price, o.list_price, o.discount_pct FROM api_demand d INDEXED BY ad_extra CROSS JOIN api_catalog c ON c.asin=d.asin CROSS JOIN api_offer o ON o.asin=d.asin LEFT JOIN products p ON p.id='amazon:'||c.asin
      WHERE (d.promo IS NOT NULL OR d.ctext IS NOT NULL) AND o.checked > ? AND o.in_stock=1 AND o.price > 0 AND c.rating >= 4 AND coalesce(p.hidden,0)=0 AND coalesce(p.fake_discount,0)=0`, [cut]],
    [`SELECT ${F}, p.category cat, p.price, p.list_price, p.discount_pct FROM products p CROSS JOIN api_catalog c ON c.asin=p.pid LEFT JOIN api_demand d ON d.asin=p.pid
      WHERE p.deal=1 AND p.last_seen > ? AND p.in_stock=1 AND p.hidden=0 AND p.fake_discount=0 AND +p.price > 0 AND c.rating >= 4`, [cut]]]);
  const g = {};
  for (const [t, rows] of [['o', offers], ['d', deals]]) for (const { cat, ...r } of rows) if (!isJunk(r.title)) (g[cat || ''] ||= { o: [], d: [] })[t].push(r);
  const old = (prev.cats || []).filter(c => !g[c]), day = new Date(now).toISOString().slice(0, 10), rd = prev.rd && prev.rd.day === day ? prev.rd : { day, r: 0, n: 0 };
  rd.r += used.r - r0; rd.n++;
  const info = { at: now, cats: Object.keys(g), offers: offers.length, deals: deals.length, rd, last_rd: prev.rd && prev.rd.day !== day ? prev.rd : prev.last_rd };
  await run([...Object.entries(g).map(([c, v]) => [PUT, [PRE + c, JSON.stringify(v)]]), ...old.map(c => [`DELETE FROM meta WHERE k=?`, [PRE + c]]), [PUT, [INFO, JSON.stringify(info)]]]);
  return info;
}

export default async function (req) {
  const q = new URL(req.url).searchParams, n = (k, d) => { const v = Number(q.get(k)); return q.has(k) && Number.isFinite(v) ? v : d; };
  const cats = (q.get('cats') || '').split(',').filter(x => /^[a-z_]{2,20}$/.test(x)).slice(0, 12), disc = n('disc', 15), min = n('price', 50), max = n('max', 1e7), offers = q.get('offers') === '1', many = Math.min(5000, Math.max(250, n('n', 250)));   // n: الدور المفتوح في القناة بياخد كل العروض الجاهزة مش أول ٢٥٠
  if (!tursoReady()) return J([], 200);
  try {
    const [m] = await one(`SELECT v FROM meta WHERE k=?`, [INFO]); let info = m ? JSON.parse(m.v) : {};
    if (Date.now() - (info.at || 0) > EVERY && Date.now() - (info.busy || 0) > 60e3) info = await build(info);
    if (q.get('info')) return J({ ...info, age_min: Math.round((Date.now() - info.at) / 6e4) }, 200);
    const want = cats.length ? cats : info.cats || [];
    if (!want.length) return J([], 200);
    const parts = (await one(`SELECT v FROM meta WHERE k IN (${want.map(() => '?').join(',')})`, want.map(c => PRE + c))).map(x => JSON.parse(x.v));
    const map = new Map(), add = (t, ok) => { for (const r of parts.flatMap(p => p[t]).filter(r => r.price >= min && r.price <= max && ok(r)).sort(top).slice(0, many)) if (!map.has(r.asin)) map.set(r.asin, r); };
    add('o', () => true);
    if (!offers) add('d', r => r.discount_pct >= disc);
    return J([...map.values()].sort(top).slice(0, many), 200, 120);
  } catch (e) { return J({ error: String(e.message).slice(0, 160) }, 500); }
}
