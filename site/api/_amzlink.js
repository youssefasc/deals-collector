// ربط جامع أمازون الهادي (api_*) بجدول products اللي بيقرا منه بوت القناة وصفحة العروض في التطبيق.
// - منتج جديد بيدخل لو خصمه ١٠٪ أو أكتر ومتوفر. الموجود بيتحدث سعره دايماً، ولو خصمه راح أو خلص بيتشال من العروض.
// - العرض اللي سعره ما اتأكدش ٢٤ ساعة بيختفي (شرط في القراية في _amz.js + تنضيف كل ساعة هنا).
import { run, one, ensure, write } from './_turso.js';
import { ingest } from './_amzcore.js';
import { classify } from './_amzplan.js';

export const MIN_DISC = 10, FRESH_H = 24;
const REST = 40, TOP = 30, SLOW = new Set(['mobile_acc', 'computer_acc', 'other', 'books_office', 'electronics', 'smartwatches']);
const TOUCH = 6 * 3600e3, BATCH = 150;
const ago = h => new Date(Date.now() - h * 3600e3).toISOString();

// ممنوع يوصل للقناة وصفحة العروض: جرابات، اسكرينات، استيك ساعات، وكابلات وريموتات بديلة وقطع صغيرة ملهاش قيمة كعرض
const DEV = 'ا?آ?يفون|iphone|سامسونج|samsung|جالا?كسي|galaxy|ا?آ?يباد|ipad|شاومي|ريدمي|redmi|xiaomi|poco|بوكو|اوبو|أوبو|oppo|ريلمي|realme|فيفو|vivo|هونر|honor|هواوي|huawei|انفينيكس|infinix|تكنو|tecno|بيكسل|pixel|موبايل|هاتف|جوال|تليفون|phone|تابلت|tablet|لاب ?توب|laptop|ماك ?بوك|macbook|ا?آ?يربودز|airpods|ريموت|ساعة|watch|كيندل|kindle';
const CASE = 'جراب|جرابات|كفر|حافظة|حافظه|غلاف|هيكل|غطاء|كيس حماية|case|cover|skin';
const JUNK = [
  /حافظ[ةه] حماي[ةه]|(?:^| )كفر |مقابض عصا|(?:غطاء|اغطية|أغطية) سيليكون.{0,40}(?:ازرار|أزرار|ل?ذراع|عصا|تحكم)/,
  /جراب/, new RegExp(`^.{0,45}(?:${CASE}).*(?:${DEV})`, 'i'), new RegExp(`^.{0,30}(?:${DEV}).{0,25}(?:${CASE})`, 'i'),
  /اسكرين[ةه]|سكرين ?بروتكتور|screen ?protector|tempered ?glass|شاش[ةه] ?حماي[ةه]|(?:واقي|حماي[ةه]|لاصق[ةه]?|طبق[ةه]) ?(?:من )?(?:ل?ل?شاش|ل?ل?عدس|ل?ل?كاميرا|زجاج)/i,
  new RegExp(`زجاج (?:ال)?(?:مقوى|مقسى|مقاوم|حماي).*(?:${DEV})|(?:${DEV}).*زجاج (?:مقوى|مقسى|حماي)`, 'i'),
  /^.{0,40}(?:حزام|سوار|استيك|أستيك|رباط) ?(?:بديل|ل?ل?ساع)|watch ?(?:band|strap)/i,
  /^.{0,30}(?:كابل|كيبل|كابلات|وصلة|وصله|دبوس|موصل|مشابك|منظم اسلاك|منظم كابلات|cable\b)/i,
  /ringke|رينجكي|spigen|سبيجن|سبايجن|حافظ[ةه] (?:حمل|تخزين)/i,
  /^.{0,25}(?:جهاز|وحد[ةه]) تحكم.{0,60}(?:تلفزيون|تليفزيون|رسيفر|ريسيفر)/,
  /^(?!.{0,25}ساع[ةه]).{0,25}(?:سوار|حلق[ةه] رياضي[ةه]|حزام).*(?:ووتش|ساع[ةه]|watch|ووب|متوافق)|^(?:ملحق سبورت|ووب )/i,
  /^.{0,40}(?:ملصقات|ستيكر|لصقات nfc)|رؤوس قلم|عصا ال[اإ]بهام|^.{0,15}(?:ا?أ?زرار تحكم)|^.{0,12}محول/i,
  /دعام[ةه]|مشد (?:طبي|ظهر|رك)|جبير[ةه]/,
];
const REMOTE = /^.{0,40}(?:ريموت|جهاز تحكم (?:عن بعد )?بديل|remote control)/i;
export const isJunk = t => { t = String(t || '').replace(/[\u064B-\u0652]/g, '').replace(/ (?:مع|with) (?:جراب|حافظ[ةه]|غطاء|كفر|ريموت|كابل|كيبل|حزام|سوار|case|remote|cable)/gi, ' '); return JUNK.some(r => r.test(t)) || (REMOTE.test(t) && !/لعب|طائر[ةه]|درون|سيار/.test(t.slice(0, 60))); };

// الأجهزة الحقيقية (موبايلات، شاشات، لابتوب، تابلت، أجهزة منزلية، ساعات ذكية): النوع من بداية الاسم + سعر أدنى عشان الإكسسوارات متدخلش
const NOT_BIG = /^.{0,30}(?:حامل|شاحن|ترابيز|طاول|ميكروفون|بخاخ|منظف|منظم|غيار|فلتر|حقيب|شنط|كيبورد|ماوس|سماع|ملحق|قاعد[ةه]|ستاند|مبرد لاب|ورق|سلة|طقم صواني|دكتور|بديل|محطة|موزع|هارد|كرسي|أقراص|اقراص|مسحوق|وساد[ةه]|لغسال|ضغط لاسلكي|سيار[ةه]|مكتب|بطارية|راوتر|مجموعة وصلات|كاميرا)/;
const BIG = [['watch', 1500, /^.{0,30}(?:ساع[ةه] (?:ذكي|هواوي|سامسونج|جالا?كسي|ابل|أبل|آبل|اكتيف|شاومي|امازفيت|واتش|جي تي)|ابل ووتش|سمارت ووتش)/i],
  ['phone', 2500, /^.{0,40}(?:موبايل|هاتف|جوال|تليفون|smartphone|انفي?نيكس|تكنو سبارك)/i], ['tv', 3000, /^.{0,40}(?:تلفزيون|تليفزيون|شاشة|television|\btv\b)/i],
  ['laptop', 6000, /^.{0,40}(?:لاب ?توب|laptop|notebook|ماك ?بوك|macbook|كمبيوتر محمول|اومني ?بوك)/i], ['tablet', 2500, /^.{0,40}(?:تابلت|ا?آ?يباد|ipad|tablet|لوحي)/i],
  ['appliance', 600, /^.{0,40}(?:غسال[ةه]|ثلاج[ةه]|فريزر|بوتاجاز|مسطح|ميكروويف|مايكروويف|تكييف|سخان|شفاط (?:مطبخ|بوتاجاز)|مكنس[ةه]|قلاي[ةه] (?:هوائي|كهربائي|بدون)|مقلاة هوائي|خلاط|محضر[ةه]? طعام|كب[ةه] كهربا|عجان|مكوا[ةه]|غلاي[ةه]|ماكين[ةه] (?:قهو|صنع|اسبريسو|حلاق)|صانع[ةه] قهو|دفاي[ةه]|مروح[ةه]|فرن|توستر|شواي[ةه]|عصار[ةه]|مجفف شعر|air fryer)/i]];
export const bigKind = x => { const t = String(x.title || ''); if (NOT_BIG.test(t) || isJunk(t)) return null; const b = BIG.find(([, min, r]) => x.price >= min && r.test(t)); return b ? b[0] : null; };

// ترتيب الجودة: الخصم مهم بس مش لوحده — التقييم وعدد المقيمين بيطلعوا الحاجة الكويسة فوق
export function quality(x) {
  const d = Math.min(60, x.discount_pct || 0), n = x.reviews || 0, r = x.rating || 0;
  let s = d + Math.min(25, 8 * Math.log10(1 + n)) + (r >= 4 && n >= 10 ? 10 : r && r < 3.5 ? -20 : 0);
  if ((x.discount_pct || 0) > 80 && n < 20) s -= 30;      // خصم خيالي من غير تقييمات = سعر أصلي مشكوك فيه
  const saved = x.list_price > x.price ? x.list_price - x.price : 0;
  s += Math.min(15, 6 * Math.log10(1 + saved / 40));      // التوفير بالجنيه: الحاجة اللي بتوفر أكتر أولى
  return Math.max(0, Math.round(s));
}
const row = (x, cat) => ({ pid: x.asin, title: x.title, image: x.image, url: x.url, price: x.price, list_price: x.list_price, in_stock: !!x.in_stock,
  discount_pct: (x.discount_pct || 0) >= MIN_DISC ? x.discount_pct : 0, category: cat, src_category: cat, score: Math.min(REST, quality(x)) });

// التنوع: أحسن ٣٠ عرض من كل قسم بياخدوا نفس الدرجات بالترتيب، فأول القايمة بيبقى عرض من كل قسم وبعدين التاني من كل قسم...
export async function rerank() {
  const rows = await one(`SELECT p.id,p.title,p.category,p.price,p.list_price,p.discount_pct,p.score,p.fake_discount,c.rating,c.reviews FROM products p LEFT JOIN api_catalog c ON c.asin=p.pid WHERE p.deal=1`);
  const st = [], byCat = {}; let junk = 0;
  for (const r of rows) {
    if (isJunk(r.title)) { junk++; st.push([`UPDATE products SET deal=0, hidden=1 WHERE id=?`, [r.id]]); continue; }
    const good = !r.fake_discount && r.discount_pct >= 15 && r.price >= 50 && r.rating >= 3.7 && r.reviews >= 10;
    (byCat[r.category || 'other'] ||= []).push({ ...r, q: quality(r), good });
  }
  // الأجهزة: ٤ في كل درجة (تقريباً واحد من كل ٥ بوستات)، ونوع ورا نوع
  const kinds = {}, picked = new Set();
  for (const x of Object.values(byCat).flat()) {
    const k = !x.fake_discount && x.discount_pct >= 15 && !(x.rating && x.rating < 3.5) && bigKind(x);
    if (k) (kinds[k] ||= []).push(x);
  }
  for (const k in kinds) kinds[k].sort((a, b) => b.q - a.q);
  const big = [];
  for (let i = 0; Object.values(kinds).some(v => v[i]); i++) for (const v of Object.values(kinds)) if (v[i]) big.push(v[i]);
  big.slice(0, 4 * TOP).forEach((x, i) => { picked.add(x.id); const to = 100 - Math.floor(i / 4); if (x.score !== to) st.push([`UPDATE products SET score=? WHERE id=?`, [to, x.id]]); });
  for (const [cat, xs] of Object.entries(byCat)) {
    let n = 0;
    for (const x of xs.sort((a, b) => b.q - a.q)) {
      if (picked.has(x.id)) continue;
      const k = x.good ? n++ : TOP, to = k < TOP ? (SLOW.has(cat) ? Math.max(REST + 1, 99 - 3 * k) : 100 - k) : Math.min(REST, x.q);
      if (x.score !== to && (k < TOP || x.score > REST)) st.push([`UPDATE products SET score=? WHERE id=?`, [to, x.id]]);
    }
  }
  if (st.length) await write(st);
  return { deals: rows.length - junk, junk, big: Object.fromEntries(Object.entries(kinds).map(([k, v]) => [k, v.length])), writes: st.length };
}

export async function link(items, cat, st) {
  const { fts } = await ensure(), L = st.link || (st.link = { after: '', filled: 0, clean: 0 });
  const live = items.filter(x => x.in_stock && x.price && (x.title || '').length >= 15 && !isJunk(x.title)).map(x => row(x, cat ? classify(cat, x.title) : null));
  if (live.length) await ingest(live, fts, { touch: TOUCH });
  const dead = items.filter(x => !x.in_stock).map(x => 'amazon:' + x.asin);
  if (dead.length) await run([[`UPDATE products SET in_stock=0, deal=0 WHERE deal=1 AND id IN (${dead.map(() => '?').join(',')})`, dead]]);
  // أول مرة: اللي اتجمع قبل الربط بيدخل على دفعات صغيرة
  if (L.after !== null) {
    const rows = await one(`SELECT o.asin,o.price,o.list_price,o.discount_pct,o.in_stock,c.title,c.image,c.url,c.category,c.rating,c.reviews FROM api_offer o JOIN api_catalog c USING(asin)
      WHERE o.asin > ? AND o.discount_pct >= ? AND o.in_stock=1 AND o.price>0 AND o.checked > ? AND length(c.title) >= 15 AND c.category IS NOT NULL ORDER BY o.asin LIMIT ${BATCH}`, [L.after, MIN_DISC, ago(FRESH_H)]);
    if (rows.length) { await ingest(rows.filter(r => !isJunk(r.title)).map(r => row(r, r.category)), fts, { touch: TOUCH }); L.filled += rows.length; }
    L.after = rows.length < BATCH ? null : rows[rows.length - 1].asin;
  }
  if (L.v !== 6 || Date.now() - (L.ranked || 0) > 2 * 3600e3) { L.last_rank = await rerank(); L.ranked = Date.now(); L.v = 6; }
  if (Date.now() - L.clean > 3600e3) { await run([[`UPDATE products SET deal=0 WHERE deal=1 AND last_seen < ?`, [ago(FRESH_H)]]]); L.clean = Date.now(); }
}
export async function linkStatus() {
  const cut = ago(FRESH_H);
  const [[c], cats] = await run([[`SELECT count(*) deals, sum(discount_pct>=15 AND price>=50 AND fake_discount=0) for_bot, sum(fake_discount=1) fake, min(last_seen) oldest, max(last_seen) newest FROM products WHERE deal=1 AND last_seen > ?`, [cut]],
    [`SELECT category, count(*) n FROM products WHERE deal=1 AND last_seen > ? GROUP BY 1 ORDER BY 2 DESC`, [cut]]]);
  return { ...c, by_cat: Object.fromEntries(cats.map(x => [x.category, x.n])) };
}
