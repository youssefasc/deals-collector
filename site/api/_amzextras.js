// وظايف من الجامع القديم (561970e) محفوظة ومقفولة لحد ما أمازون توفّر بياناتها في وسيلة الوصول الرسمية:
//   الكوبونات (coupon_loop / coupon_of / _promo_text) + صفحة White Friday (discover / sweep_loop).
export const COUPONS_ON = true, WHITE_FRIDAY_ON = false;
export const EXTRA_TABLES = [`CREATE TABLE IF NOT EXISTS api_coupons (asin TEXT PRIMARY KEY, discount TEXT, seen TEXT)`,
  `CREATE TABLE IF NOT EXISTS api_demand (asin TEXT PRIMARY KEY, bought INTEGER DEFAULT 0, promo TEXT, ctext TEXT, at TEXT)`];
const COUPON = /(?:وفّ?ر|Save)\s*([\d.,]+\s*(?:%|٪|جنيه|EGP)?|EGP\s*[\d.,]+)\s*(?:مع|بال|ب)?\s*(?:كوبون|الكوبون|with coupon|coupon)/i;
const AR = s => String(s || '').replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/٫/g, '.');
export const couponOf = txt => { const m = AR(txt).match(COUPON); return m ? m[1].trim() : null; };
export function promoText(pr) {
  for (const p of pr.promotions || []) {
    const t = ((p.label && p.label.fragments) || []).map(f => f.text || (f.money ? Math.round(+f.money.amount).toLocaleString('en') + ' جنيه' : '')).join('') + ((p.messaging && p.messaging.text) || '');
    if (t.trim()) return t.trim();
  }
  return null;
}
export const couponRows = (items, now) => !COUPONS_ON ? [] : items.filter(x => x.coupon).map(x =>
  [`INSERT INTO api_coupons(asin,discount,seen) VALUES(?,?,?) ON CONFLICT(asin) DO UPDATE SET discount=excluded.discount, seen=excluded.seen`, [x.asin, x.coupon, now]]);
// White Friday: المتاح رسمياً هو شارة العرض (deal badge) — بتتسجل مع السعر، والحدث بيتعرف منها
export const eventOf = badge => /white friday|black friday|وايت فرايداي|الجمعة البيضاء|بلاك فرايداي/i.test(badge || '') ? 'white_friday' : null;
