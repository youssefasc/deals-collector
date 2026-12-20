// التأكد من السعر لحظة فتح المنتج: طلب واحد لبريد فاست (نفس الرف اللي المنتج عليه) — من غير أي كتابة في القاعدة.
import { SB, KEY, pass } from './_sb.js';
export const config = { runtime: 'edge', regions: ['fra1'] };   // فرانكفورت: أقرب لمصر، وبريد فاست بيرد عليه
const WH = '69de2061d0d4df1b5bd3f5e5';   // نفس فرع الجامع (أسعار بريد فاست واحدة في كل الفروع)
const J = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json', 'cache-control': 'public, s-maxage=30' } });
export default async function (req) {
  const u = new URL(req.url);
  if (u.searchParams.get('checked')) return pass('store_checked?select=store,at', 20);
  const id = u.searchParams.get('id') || '';
  const m = id.match(/^breadfast:(\d{1,12})$/);
  if (!m) return J({ ok: false, reason: 'unsupported' });
  try {
    const [row] = await (await fetch(SB + 'products?id=eq.' + encodeURIComponent(id) + '&select=ref', { headers: { apikey: KEY, Authorization: 'Bearer ' + KEY } })).json();
    if (!row || !/^\d{1,12}$/.test(row.ref || '')) return J({ ok: false, reason: 'no_ref' });
    const r = await fetch(`https://www.breadfast.com/warehouses-service/warehouses/subcategories/${row.ref}?serve=now&warehouseId=${WH}`,
      { headers: { 'User-Agent': 'OroodBot/1.0 (+https://orood-eg.vercel.app)', Accept: 'application/json' }, signal: AbortSignal.timeout(8000) });
    if (!r.ok) return J({ ok: false, reason: 'store_' + r.status });
    const items = await r.json();
    const it = (Array.isArray(items) ? items : []).find(x => String(x.id) === m[1]);
    if (!it) return J({ ok: true, found: false, at: new Date().toISOString() });
    const price = +it.price || 0, sale = +it.salePrice || 0, cur = sale > 0 && sale < price ? sale : price;
    return J({ ok: true, found: true, price: Math.round(cur * 100) / 100, list: cur < price ? price : null, in_stock: (+it.stock || 0) > 0, at: new Date().toISOString() });
  } catch (e) { return J({ ok: false, reason: 'error' }); }
}
