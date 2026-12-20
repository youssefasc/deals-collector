// جامع أمازون مصر — شغال على Vercel وبيكتب في Turso على طول. مفيش أي علاقة بـ Supabase.
// GitHub Actions بينادي الرابط ده ورا بعض طول الوقت (بمفتاح سري). كل نداء بيشتغل ~١٨ ثانية ويحفظ مكان وقوفه في Turso.
// صفحات البحث العامة بس، بسرعة هادية، من غير أي تمويه أو تخطّي حماية. لو أمازون طلبت نهدى بنستنى تلقائياً.
import { tursoReady, ensure, run, one } from './_turso.js';
import { ingest, snapshot, expire } from './_amzcore.js';
export const config = { runtime: 'edge' };

// التشغيل مسموح بس لتشغيلة GitHub Actions الحقيقية من ريبو youssefasc/deals-collector (توكن OIDC موقّع من GitHub — مفيش أي سر محفوظ)
const ISS = 'https://token.actions.githubusercontent.com', AUD = 'orood-amazon', REPO = 'youssefasc/deals-collector';
let jwks = { at: 0, keys: [] };
const b64u = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - s.length % 4) % 4)), c => c.charCodeAt(0));
async function fromGitHub(req) {
  try {
    const tok = (req.headers.get('authorization') || '').replace(/^Bearer /, '');
    const [h, p, sig] = tok.split('.');
    if (!sig) return false;
    const head = JSON.parse(new TextDecoder().decode(b64u(h))), body = JSON.parse(new TextDecoder().decode(b64u(p)));
    if (head.alg !== 'RS256' || body.iss !== ISS || body.aud !== AUD || body.repository !== REPO || body.ref !== 'refs/heads/main'
        || !(body.exp * 1000 > Date.now())) return false;
    if (Date.now() - jwks.at > 3600e3 || !jwks.keys.some(k => k.kid === head.kid))
      jwks = { at: Date.now(), keys: (await (await fetch(ISS + '/.well-known/jwks')).json()).keys || [] };
    const jwk = jwks.keys.find(k => k.kid === head.kid);
    if (!jwk) return false;
    const key = await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: 'RS256', ext: true },
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
    return await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, b64u(sig), new TextEncoder().encode(h + '.' + p));
  } catch (e) { return false; }
}
const BUDGET = 18000;
const HOT_EVERY = 10 * 60e3;   // أول صفحة من كل قسم كل ١٠ دقايق
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36';
const TAG = '3rodmattfwt4-21';
const J = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const DEAL = 'p_n_deal_type%3A26901036031';
const SOURCES = [
  [`rh=n%3A21832868031%2C${DEAL}&fs=true`, 'phones'], [`rh=n%3A21832872031%2C${DEAL}&fs=true`, 'computers'],
  [`rh=n%3A21832881031%2C${DEAL}&fs=true`, 'tvs_node'], [`rh=n%3A21832869031%2C${DEAL}&fs=true`, 'audio'],
  [`rh=n%3A21832878031%2C${DEAL}&fs=true`, 'smartwatches'], [`rh=n%3A18020637031%2C${DEAL}&fs=true`, 'grocery'],
  [`i=grocery&rh=${DEAL}`, 'grocery'], [`i=hpc&rh=${DEAL}`, 'health'],
  [`i=baby&rh=${DEAL}`, 'kids'], [`i=beauty&rh=${DEAL}`, 'beauty'],
  ...[['18018103031', 'electronics'], ['18020638031', 'grocery'], ['18021876031', 'health'], ['18017989031', 'beauty'],
    ['18021934031', 'home'], ['18018166031', 'fashion'], ['18022561031', 'gaming'], ['18017932031', 'kids'],
    ['18022504031', 'kids'], ['18022447031', 'sports'], ['18021991031', 'home'], ['18022276031', 'books_office'],
    ['18017875031', 'auto'], ['18022333031', 'other'], ['18019024031', 'home'], ['18017808031', 'other'],
    ['18022048031', 'other'], ['18022219031', 'other'], ['18029450031', 'other']].map(([n, c]) => [`rh=n%3A${n}%2C${DEAL}`, c]),
];

const BOOK = /غلاف ورقي|غلاف مقوى|غلاف عادي|غلاف لين|Paperback|Hardcover|Kindle|كيندل|ISBN/i;
const AR = '٠١٢٣٤٥٦٧٨٩';
const amzNum = s => {
  if (!s) return null;
  s = s.replace(/[٠-٩]/g, d => String(AR.indexOf(d))).replace(/٬/g, ',').replace(/٫/g, '.');
  const v = parseFloat(s.replace(/[^0-9.,]/g, '').replace(/,/g, ''));
  return isNaN(v) ? null : v;
};
function cards(h) {
  const out = [];
  for (const seg0 of h.split('data-component-type="s-search-result"').slice(1)) {
    const seg = seg0.slice(0, 25000);
    const asin = (seg.match(/data-asin="([A-Z0-9]{10})"/) || [])[1];
    if (!asin || /puis-sponsored-label-text/.test(seg)) continue;
    const title = (seg.match(/<h2[^>]*aria-label="([^"]+)"/) || seg.match(/<h2[^>]*>[\s\S]*?<span[^>]*>([^<]+)<\/span>/) || [])[1] || '';
    let price = null, list = null;
    for (const p of seg.matchAll(/<span class="a-price(?: a-text-price)?"[^>]*>\s*<span class="a-offscreen">([^<]+)<\/span>/g)) {
      if (p[0].includes('a-text-price')) list ??= amzNum(p[1]); else price ??= amzNum(p[1]);
    }
    const img = (seg.match(/<img[^>]*class="s-image"[^>]*src="([^"]+)"/) || seg.match(/class="s-image"[^>]*?src="([^"]+)"/) || [])[1] || null;
    const text = seg.replace(/<[^>]+>/g, ' ');
    out.push({ asin, title: title.replace(/&amp;/g, '&').replace(/&quot;/g, '"').trim(), price, list, img,
      oos: /غير متوفر|Currently unavailable/i.test(text), book: BOOK.test(text) });
  }
  return { out, hasNext: /s-pagination-next(?![^"]*s-pagination-disabled)/.test(h) && !/s-pagination-next[^"]*s-pagination-disabled/.test(h) };
}

const ACC = /جراب|كفر|غطاء|حافظة|اسكرينة|واقي|لاصقة|شاحن|كابل|كيبل|حامل|ستاند|سماعة|باور ?بانك|case|cover|protector|charger|cable|holder|stand|adapter|mount|strap|sleeve|bag|حقيبة|شنطة/i;
function guessCat(t) {
  t = t.toLowerCase();
  const m = [['تابلت', 'tablets'], ['ايباد', 'tablets'], ['ipad', 'tablets'], ['لابتوب', 'laptops'], ['laptop', 'laptops'],
    ['شاشة', 'tvs'], ['تلفزيون', 'tvs'], ['tv', 'tvs'], ['ساعة', 'smartwatches'], ['watch', 'smartwatches'],
    ['سماع', 'audio'], ['headphone', 'audio'], ['earbud', 'audio'], ['سبيكر', 'audio'],
    ['جراب', 'mobile_acc'], ['شاحن', 'mobile_acc'], ['كابل', 'mobile_acc'], ['باور بانك', 'mobile_acc'], ['cable', 'mobile_acc'], ['charger', 'mobile_acc'], ['power bank', 'mobile_acc'],
    ['موبايل', 'mobiles'], ['هاتف', 'mobiles'], ['iphone', 'mobiles'], ['ايفون', 'mobiles'], ['router', 'electronics'],
    ['galaxy', 'mobiles'], ['جالكسي', 'mobiles'], ['بلايستيشن', 'gaming'], ['playstation', 'gaming']];
  for (const [k, c] of m) if (t.includes(k)) return c;
  return 'electronics';
}
function classify(cat, t) {
  if (cat === 'phones') {
    if (ACC.test(t)) return 'mobile_acc';
    if (/تابلت|تاب |ايباد|آيباد|ipad|tablet|galaxy tab|\bpad\b/i.test(t)) return 'tablets';
    if (/موبايل|هاتف|جوال|تليفون|iphone|galaxy|redmi|xiaomi|poco|oppo|realme|vivo|honor|infinix|tecno|nokia|motorola|phone/i.test(t)) return 'mobiles';
    return 'mobile_acc';
  }
  if (cat === 'computers') {
    if (ACC.test(t)) return 'computer_acc';
    if (/لابتوب|لاب توب|laptop|notebook|macbook|chromebook/i.test(t)) return 'laptops';
    if (/تابلت|ايباد|آيباد|ipad|tablet/i.test(t)) return 'tablets';
    return 'computer_acc';
  }
  if (cat === 'tvs_node') return /تلفزيون|تليفزيون|شاشة|\btv\b|television|oled|qled/i.test(t) && !ACC.test(t) ? 'tvs' : 'electronics';
  if (cat === 'electronics') return guessCat(t);
  return cat;
}

class Blocked extends Error {}
async function page(s, pg) {
  const [part, cat] = SOURCES[s];
  const r = await fetch(`https://www.amazon.eg/s?${part}&language=ar_AE&page=${pg}`, {
    headers: { 'User-Agent': UA, 'Accept-Language': 'ar-EG,ar;q=0.9,en;q=0.8', Accept: 'text/html,*/*;q=0.8' },
    signal: AbortSignal.timeout(9000) });
  const h = await r.text();
  if (r.status === 403 || r.status === 429 || r.status === 503 || (/captcha/i.test(h.slice(0, 5000)) && !/s-search-result/.test(h)))
    throw new Blocked('amazon ' + r.status);
  if (!r.ok) throw new Error('amazon ' + r.status);
  const { out, hasNext } = cards(h);
  const items = [];
  for (const x of out) {
    if (x.book || /^[0-9]{9}[0-9X]$/.test(x.asin) || !x.price || !(x.list && x.list > x.price)) continue;
    items.push({ pid: x.asin, title: x.title.slice(0, 300), image: x.img ? x.img.replace(/\._[^/]*_\./, '._AC_SL500_.') : null,
      url: `https://www.amazon.eg/dp/${x.asin}?tag=${TAG}`, price: x.price, list_price: x.list,
      discount_pct: Math.round((1 - x.price / x.list) * 100), category: classify(cat, x.title), src_category: 'search:' + cat, in_stock: !x.oos });
  }
  return { items, more: hasNext && out.length > 0 };
}

async function getState() {
  const [r] = await one(`SELECT v FROM meta WHERE k='collector'`);
  const v = r ? JSON.parse(r.v) : {};
  return { full: v.full || { s: 0, page: 1, started: new Date().toISOString(), items: 0 }, hot: v.hot || { s: null, next: 0 },
    wait_until: v.wait_until || 0, fails: v.fails || 0, last: v.last || null, expire_at: v.expire_at || 0 };
}
const putState = st => run([[`INSERT INTO meta(k,v) VALUES('collector',?) ON CONFLICT(k) DO UPDATE SET v=excluded.v`, [JSON.stringify(st)]]]);

export default async function (req) {
  // حالة الجامع (من غير أي أسرار): ?status=1
  if (new URL(req.url).searchParams.get('status') && tursoReady()) {
    const st = await getState();
    return J({ last: st.last, fails: st.fails, waiting_sec: Math.max(0, Math.round((st.wait_until - Date.now()) / 1000)), full: { s: st.full.s, page: st.full.page, items: st.full.items, prev: st.full.prev || null } });
  }
  if (!(await fromGitHub(req))) return J({ ok: false }, 403);
  if (!tursoReady()) return J({ ok: false, reason: 'turso_not_connected' }, 503);
  const t0 = Date.now();
  const { fts } = await ensure();
  const st = await getState();
  if (Date.now() < st.wait_until) return J({ ok: true, waiting_sec: Math.round((st.wait_until - Date.now()) / 1000) });
  const got = []; let pages = 0, mode = '', err = null;
  try {
    while (Date.now() - t0 < BUDGET) {
      const hot = st.hot.s !== null || Date.now() >= st.hot.next;
      mode = hot ? 'hot' : 'full';
      if (hot) {
        if (st.hot.s === null) st.hot.s = 0;
        const r = await page(st.hot.s, 1); pages++; got.push(...r.items);
        st.hot.s++;
        if (st.hot.s >= SOURCES.length) st.hot = { s: null, next: Date.now() + HOT_EVERY };
      } else {
        const f = st.full;
        const r = await page(f.s, f.page); pages++; got.push(...r.items); f.items += r.items.length;
        if (!r.more || f.page >= 100) { f.s++; f.page = 1; } else f.page++;
        if (f.s >= SOURCES.length) st.full = { s: 0, page: 1, started: new Date().toISOString(), items: 0, prev: { items: f.items, started: f.started, ended: new Date().toISOString() } };
      }
      st.fails = 0;
      await sleep(hot ? 1200 + Math.random() * 600 : 2200 + Math.random() * 800);
    }
  } catch (e) {
    err = String(e).slice(0, 200);
    st.fails = (st.fails || 0) + 1;
    // أمازون طلبت نهدى → نستنى ١٠ د، ٢٠، ٤٠ … لحد ٦ ساعات. أي خطأ تاني: دقيقتين
    const min = e instanceof Blocked ? Math.min(360, 10 * 2 ** (st.fails - 1)) : 2;
    st.wait_until = Date.now() + min * 60e3;
  }
  let res = { items: 0, inserted: 0, changed: 0, touched: 0 };
  if (got.length) res = await ingest(got, fts);
  st.last = { at: new Date().toISOString(), mode, pages, ...res, err };
  let expired = 0, snap = false;
  if (Date.now() - t0 < 20000 && Date.now() - (st.expire_at || 0) > 5 * 60e3) {
    expired = await expire(); snap = await snapshot(false); st.expire_at = Date.now();
  }
  await putState(st);
  return J({ ok: !err, mode, pages, ...res, expired, snapshot: snap, err, ms: Date.now() - t0 });
}
