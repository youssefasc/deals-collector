// اختيار عروض القناة: الأكتر شراء الشهر اللي فات، وبعده الأكتر تقييمات. للبوت بس، ومبيغيرش أي حاجة في ترتيب الموقع أو التطبيق.
import { run, tursoReady } from './_turso.js';
import { isJunk } from './_amzlink.js';
import { EXTRA_TABLES } from './_amzextras.js';
export const config = { runtime: 'edge' };
const J = (o, s, age) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': age ? `public, s-maxage=${age}, stale-while-revalidate=300` : 'no-store' } });
const F = `c.asin, c.title, c.image, c.category, c.rating, coalesce(c.reviews,0) reviews, coalesce(d.bought,0) bought, d.promo, d.ctext`;
const O = `ORDER BY coalesce(d.bought,0) DESC, coalesce(c.reviews,0) DESC LIMIT 250`;
export default async function (req) {
  const q = new URL(req.url).searchParams, n = (k, d) => { const v = Number(q.get(k)); return q.has(k) && Number.isFinite(v) ? v : d; };
  const cats = (q.get('cats') || '').split(',').filter(x => /^[a-z_]{2,20}$/.test(x)).slice(0, 12), disc = n('disc', 15), min = n('price', 50), max = n('max', 1e7), offers = q.get('offers') === '1';
  if (!tursoReady()) return J([], 200);
  const cut = new Date(Date.now() - 864e5).toISOString(), inn = c => cats.length ? ` AND ${c} IN (${cats.map(() => '?').join(',')})` : '';
  try {
    const st = [
      // عروض إضافية (كوبون / اشتري واحصل على) حتى لو من غير خصم مكتوب
      [`SELECT ${F}, o.price, o.list_price, o.discount_pct FROM api_demand d JOIN api_catalog c USING(asin) JOIN api_offer o USING(asin) LEFT JOIN products p ON p.id='amazon:'||c.asin
        WHERE (d.promo IS NOT NULL OR d.ctext IS NOT NULL) AND o.checked > ? AND o.in_stock=1 AND o.price BETWEEN ? AND ? AND c.rating >= 4 AND coalesce(p.hidden,0)=0 AND coalesce(p.fake_discount,0)=0${inn('c.category')} ${O}`, [cut, min, max, ...cats]]];
    if (!offers) st.push([`SELECT ${F}, p.price, p.list_price, p.discount_pct FROM products p JOIN api_catalog c ON c.asin=p.pid LEFT JOIN api_demand d ON d.asin=p.pid
        WHERE p.deal=1 AND p.last_seen > ? AND p.in_stock=1 AND p.hidden=0 AND p.fake_discount=0 AND p.price BETWEEN ? AND ? AND p.discount_pct >= ? AND c.rating >= 4${inn('p.category')} ${O}`, [cut, min, max, disc, ...cats]]);
    const m = new Map();
    for (const r of (await run([...EXTRA_TABLES, ...st])).slice(EXTRA_TABLES.length).flat()) if (!m.has(r.asin) && !isJunk(r.title)) m.set(r.asin, r);
    return J([...m.values()].sort((a, b) => b.bought - a.bought || b.reviews - a.reviews).slice(0, 250), 200, 120);
  } catch (e) { return J({ error: String(e.message).slice(0, 160) }, 500); }
}
