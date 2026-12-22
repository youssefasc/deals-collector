// عميل Amazon Creators API الرسمي (بديل PA-API). المفاتيح من متغيرات Vercel بس: AMZ_CREATORS_ID / AMZ_CREATORS_SECRET / AMZ_CREATORS_VERSION
const ID = process.env.AMZ_CREATORS_ID || '', SECRET = process.env.AMZ_CREATORS_SECRET || '';
const VER = String(process.env.AMZ_CREATORS_VERSION || '3.2').replace(/^v/i, '');
const BASE = process.env.AMZ_CREATORS_BASE || 'https://creatorsapi.amazon';
const TAG = process.env.AMZ_CREATORS_TAG || '3rodmattfwt4-21';
const MARKET = 'www.amazon.eg';
const TOKENS = {
  '2.1': 'https://creatorsapi.auth.us-east-1.amazoncognito.com/oauth2/token', '2.2': 'https://creatorsapi.auth.eu-south-2.amazoncognito.com/oauth2/token',
  '2.3': 'https://creatorsapi.auth.us-west-2.amazoncognito.com/oauth2/token', '3.1': 'https://api.amazon.com/auth/o2/token',
  '3.2': 'https://api.amazon.co.uk/auth/o2/token', '3.3': 'https://api.amazon.co.jp/auth/o2/token' };
export const creatorsReady = () => !!(ID && SECRET);

export class ApiError extends Error {
  constructor(status, reason, msg) { super(`${status} ${reason}`); this.status = status; this.reason = reason; this.detail = msg; }
}
let tok = { v: '', until: 0 };
async function token() {
  if (tok.v && Date.now() < tok.until) return tok.v;
  const url = process.env.AMZ_CREATORS_TOKEN_URL || TOKENS[VER];
  if (!url) throw new ApiError(0, 'BadVersion', 'AMZ_CREATORS_VERSION');
  const lwa = VER.startsWith('3');
  const f = { grant_type: 'client_credentials', client_id: ID, client_secret: SECRET, scope: lwa ? 'creatorsapi::default' : 'creatorsapi/default' };
  const r = await fetch(url, { method: 'POST', signal: AbortSignal.timeout(9000),
    headers: { 'Content-Type': lwa ? 'application/json' : 'application/x-www-form-urlencoded' },
    body: lwa ? JSON.stringify(f) : new URLSearchParams(f).toString() });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.access_token) throw new ApiError(r.status, 'Token:' + (j.error || 'failed'), '');
  tok = { v: j.access_token, until: Date.now() + ((j.expires_in || 3600) - 120) * 1000 };
  return tok.v;
}
const wait = ms => new Promise(r => setTimeout(r, ms));
// محاولة تانية بس في الحالات اللي أمازون نفسها بتطلب فيها كده (429 و5xx) وبالمدة اللي بتحددها. الرفض (401/403) مبيتكررش
async function call(op, body, { method = 'POST', tries = 3 } = {}) {
  let fresh = false;
  for (let n = 1; ; n++) {
    const t = await token();
    let r;
    try {
      r = await fetch(`${BASE}/catalog/v1/${op}`, { method, signal: AbortSignal.timeout(9000),
        headers: { 'Content-Type': 'application/json', 'x-marketplace': MARKET, Authorization: `Bearer ${t}${VER.startsWith('2') ? ', Version ' + VER : ''}` },
        body: JSON.stringify(op.includes('Feed') ? { marketplace: MARKET, partnerTag: TAG, ...body }
          : { marketplace: MARKET, partnerTag: TAG, languagesOfPreference: ['ar_AE'], currencyOfPreference: 'EGP', ...body }) });
    } catch (e) { if (n >= tries) throw new ApiError(0, 'Network', String(e.name)); await wait(1000 * 2 ** n); continue; }
    const j = await r.json().catch(() => ({}));
    if (r.ok) return j;
    if (r.status === 401 && j.reason === 'TokenExpired' && !fresh) { fresh = true; tok = { v: '', until: 0 }; continue; }
    const e = new ApiError(r.status, j.reason || j.type || 'Error', String(j.message || '').slice(0, 200));
    const ra = Number(r.headers.get('retry-after')); e.retryAfter = ra > 0 ? ra : null;
    if ((r.status === 429 || r.status >= 500) && n < tries && (ra || 0) <= 5) { await wait(ra > 0 ? ra * 1000 : 1000 * 2 ** n); continue; }
    throw e;
  }
}
const CATALOG = ['itemInfo.title', 'itemInfo.byLineInfo', 'images.primary.large', 'customerReviews.count', 'customerReviews.starRating'];
const OFFERS = ['offersV2.listings.price', 'offersV2.listings.availability', 'offersV2.listings.condition', 'offersV2.listings.isBuyBoxWinner', 'offersV2.listings.dealDetails'];

// منتج من رد أمازون → شكل ثابت. السعر من عرض الشراء الأساسي (جديد) بس.
export function parse(x) {
  const ls = (x.offersV2 && x.offersV2.listings) || [];
  const fresh = ls.filter(l => !l.condition || !l.condition.value || l.condition.value === 'New');
  const l = fresh.find(l => l.isBuyBoxWinner) || fresh[0] || null;
  const p = l && l.price, price = p && p.money && p.money.currency === 'EGP' ? Number(p.money.amount) : null;
  const list = p && p.savingBasis && p.savingBasis.money ? Number(p.savingBasis.money.amount) : null;
  const av = (l && l.availability && l.availability.type) || null, d = l && l.dealDetails;
  const rv = x.customerReviews || {}, ii = x.itemInfo || {}, img = x.images && x.images.primary && x.images.primary.large;
  return { asin: x.asin, title: (ii.title && ii.title.displayValue) || null, brand: (ii.byLineInfo && ii.byLineInfo.brand && ii.byLineInfo.brand.displayValue) || null,
    image: (img && img.url) || null, url: x.detailPageURL || null,
    rating: (rv.starRating && Number(rv.starRating.value)) || null, reviews: rv.count ?? null,
    price: price > 0 ? price : null, list_price: price > 0 && list > price ? list : null,
    discount_pct: price > 0 && list > price ? Math.round((1 - price / list) * 100) : null, basis: list > price ? p.savingBasis.savingBasisType || null : null,
    in_stock: price > 0 && !['OUT_OF_STOCK', 'UNAVAILABLE'].includes(av) ? 1 : 0, availability: av,
    deal_end: (d && d.endTime) || null, deal_badge: (d && d.badge) || null, prime_only: d && d.accessType === 'PRIME_EXCLUSIVE' ? 1 : 0 };
}
export async function search({ keywords, searchIndex, browseNodeId, page = 1, minSaving, minPrice, maxPrice }) {
  const b = { keywords, searchIndex, itemPage: page, itemCount: 10, resources: [...CATALOG, ...OFFERS] };
  if (browseNodeId) b.browseNodeId = browseNodeId;
  if (minSaving) b.minSavingPercent = minSaving;
  if (minPrice) b.minPrice = Math.round(minPrice * 100);   // الـAPI بياخد السعر بالقرش
  if (maxPrice) b.maxPrice = Math.round(maxPrice * 100);
  const j = await call('searchItems', b), s = j.searchResult || {};
  return { items: (s.items || []).map(parse), total: s.totalResultCount || 0 };
}
export async function getItems(asins) {
  const j = await call('getItems', { itemIds: asins.slice(0, 10), itemIdType: 'ASIN', resources: [...CATALOG, ...OFFERS] });
  return ((j.itemsResult && j.itemsResult.items) || []).map(parse);
}
// هل العنوان الرسمي بيرد على سيرفرنا؟ (طلب من غير مفاتيح، المتوقع 401 مش 503)
export async function reach() {
  const r = await fetch(`${BASE}/catalog/v1/getItems`, { method: 'POST', signal: AbortSignal.timeout(9000), headers: { 'Content-Type': 'application/json', 'x-marketplace': MARKET }, body: '{}' });
  return { status: r.status, body: (await r.text()).slice(0, 200) };
}
// فحص كل باب رسمي لوحده: التوكن، بيانات منتج، البحث، ملفات المنتجات. بيرجع حالة كل واحد من غير أي أسرار
export async function doors() {
  const o = {}, t = async (k, f) => { try { o[k] = { ok: true, ...(await f()) }; } catch (e) { o[k] = { ok: false, status: e.status ?? null, reason: e.reason || String(e.message).slice(0, 80), message: e.detail || null }; } };
  await t('token', async () => { await token(); return {}; });
  if (!o.token.ok) return o;
  await t('getItems', async () => ({ items: (await getItems(['B091KPDHYP', 'B0CN1FKCGY'])).length })); await wait(1100);
  await t('searchItems', async () => ({ total: (await search({ keywords: 'قهوة', searchIndex: 'Grocery' })).total })); await wait(1100);
  await t('listFeeds', async () => ({ feeds: ((await call('listFeeds', {}, { tries: 1 })).feeds || []).map(f => f.feedName).slice(0, 20) }));
  return o;
}
