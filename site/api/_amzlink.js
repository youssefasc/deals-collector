// ربط جامع أمازون الهادي (api_*) بجدول products اللي بيقرا منه بوت القناة وصفحة العروض في التطبيق.
// - منتج جديد بيدخل لو خصمه ١٠٪ أو أكتر ومتوفر. الموجود بيتحدث سعره دايماً، ولو خصمه راح أو خلص بيتشال من العروض.
// - العرض اللي سعره ما اتأكدش ٢٤ ساعة بيختفي (شرط في القراية في _amz.js + تنضيف كل ساعة هنا).
import { run, one, ensure } from './_turso.js';
import { ingest } from './_amzcore.js';
import { classify } from './_amzplan.js';

export const MIN_DISC = 10, FRESH_H = 24;
const TOUCH = 6 * 3600e3, BATCH = 150;
const ago = h => new Date(Date.now() - h * 3600e3).toISOString();

// ترتيب الجودة: الخصم مهم بس مش لوحده — التقييم وعدد المقيمين بيطلعوا الحاجة الكويسة فوق
export function quality(x) {
  const d = Math.min(60, x.discount_pct || 0), n = x.reviews || 0, r = x.rating || 0;
  let s = d + Math.min(25, 8 * Math.log10(1 + n)) + (r >= 4 && n >= 10 ? 10 : r && r < 3.5 ? -20 : 0);
  if ((x.discount_pct || 0) > 80 && n < 20) s -= 30;      // خصم خيالي من غير تقييمات = سعر أصلي مشكوك فيه
  return Math.max(0, Math.min(100, Math.round(s)));
}
const row = (x, cat) => ({ pid: x.asin, title: x.title, image: x.image, url: x.url, price: x.price, list_price: x.list_price, in_stock: !!x.in_stock,
  discount_pct: (x.discount_pct || 0) >= MIN_DISC ? x.discount_pct : 0, category: cat, src_category: cat, score: quality(x) });

export async function link(items, cat, st) {
  const { fts } = await ensure(), L = st.link || (st.link = { after: '', filled: 0, clean: 0 });
  const live = items.filter(x => x.in_stock && x.price && (x.title || '').length >= 15).map(x => row(x, cat ? classify(cat, x.title) : null));
  if (live.length) await ingest(live, fts, { touch: TOUCH });
  const dead = items.filter(x => !x.in_stock).map(x => 'amazon:' + x.asin);
  if (dead.length) await run([[`UPDATE products SET in_stock=0, deal=0 WHERE deal=1 AND id IN (${dead.map(() => '?').join(',')})`, dead]]);
  // أول مرة: اللي اتجمع قبل الربط بيدخل على دفعات صغيرة
  if (L.after !== null) {
    const rows = await one(`SELECT o.asin,o.price,o.list_price,o.discount_pct,o.in_stock,c.title,c.image,c.url,c.category,c.rating,c.reviews FROM api_offer o JOIN api_catalog c USING(asin)
      WHERE o.asin > ? AND o.discount_pct >= ? AND o.in_stock=1 AND o.price>0 AND o.checked > ? AND length(c.title) >= 15 AND c.category IS NOT NULL ORDER BY o.asin LIMIT ${BATCH}`, [L.after, MIN_DISC, ago(FRESH_H)]);
    if (rows.length) { await ingest(rows.map(r => row(r, r.category)), fts, { touch: TOUCH }); L.filled += rows.length; }
    L.after = rows.length < BATCH ? null : rows[rows.length - 1].asin;
  }
  if (Date.now() - L.clean > 3600e3) { await run([[`UPDATE products SET deal=0 WHERE deal=1 AND last_seen < ?`, [ago(FRESH_H)]]]); L.clean = Date.now(); }
}
export async function linkStatus() {
  const cut = ago(FRESH_H);
  const [[c], cats] = await run([[`SELECT count(*) deals, sum(discount_pct>=15 AND price>=50 AND fake_discount=0) for_bot, sum(fake_discount=1) fake, min(last_seen) oldest, max(last_seen) newest FROM products WHERE deal=1 AND last_seen > ?`, [cut]],
    [`SELECT category, count(*) n FROM products WHERE deal=1 AND last_seen > ? GROUP BY 1 ORDER BY 2 DESC`, [cut]]]);
  return { ...c, by_cat: Object.fromEntries(cats.map(x => [x.category, x.n])) };
}
