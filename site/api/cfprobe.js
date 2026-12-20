// فحص مؤقت: هل كارفور مصر بيرد على طلب عادي من شبكة Vercel؟ (هيتمسح بعد الفحص)
export const config = { runtime: 'edge' };
export default async function () {
  const out = {};
  for (const [k, u] of [['robots', 'https://www.carrefouregypt.com/robots.txt'], ['cat', 'https://www.carrefouregypt.com/mafegy/ar/c/FEGY1500000']]) {
    const t = Date.now();
    try {
      const r = await fetch(u, { headers: { 'User-Agent': 'OroodBot/1.0 (+https://orood-eg.vercel.app)', 'Accept': 'text/html,*/*', 'Accept-Language': 'ar,en;q=0.8' }, signal: AbortSignal.timeout(12000) });
      const h = await r.text();
      out[k] = { s: r.status, len: h.length, ms: Date.now() - t, products: (h.match(/"productId"/g) || []).length, head: h.slice(0, 200) };
    } catch (e) { out[k] = { err: String(e).slice(0, 120), ms: Date.now() - t }; }
  }
  return new Response(JSON.stringify(out), { headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });
}
