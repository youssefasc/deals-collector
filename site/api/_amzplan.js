// منطق الاكتشاف بتاع الجامع القديم (561970e): أقسام × شرايح سعر × صفحات — من غير أي علاقة بطريقة الوصول.
export const BANDS = [[1, 100], [100, 250], [250, 500], [500, 1000], [1000, 2500], [2500, 5000], [5000, 15000], [15000, 200000]];
// [رقم القسم القديم، فهرس البحث الرسمي، القسم عندنا، كلمات البداية] — الـAPI بيطلب كلمة مع كل بحث
export const DEPTS = [
  ['21832868031', 'Electronics', 'phones', ['موبايل', 'جراب', 'شاحن']], ['21832872031', 'Electronics', 'computers', ['لابتوب', 'ماوس', 'كيبورد']],
  ['21832881031', 'Electronics', 'tvs_node', ['شاشة', 'ريسيفر']], ['21832869031', 'Electronics', 'audio', ['سماعة', 'مكبر صوت']],
  ['21832878031', 'Electronics', 'smartwatches', ['ساعة ذكية', 'سوار']], ['18020637031', 'Grocery', 'grocery', ['قهوة', 'شاي', 'زيت', 'مكرونة', 'شوكولاتة']],
  ['18018103031', 'Electronics', 'electronics', ['كاميرا', 'راوتر', 'بطارية']], ['18020638031', 'Grocery', 'grocery', ['تونة', 'بسكويت', 'عسل', 'لبن']],
  ['18021876031', 'HealthPersonalCare', 'health', ['منظف', 'مناديل', 'مسحوق غسيل', 'معجون اسنان']], ['18017989031', 'Beauty', 'beauty', ['شامبو', 'كريم', 'عطر', 'مكياج']],
  ['18021934031', 'Home', 'home', ['حلة', 'خلاط', 'مفرش', 'مكنسة']], ['18018166031', 'Fashion', 'fashion', ['حذاء', 'تيشيرت', 'شنطة']],
  ['18022561031', 'VideoGames', 'gaming', ['بلايستيشن', 'يد تحكم']], ['18017932031', 'Baby', 'kids', ['حفاضات', 'رضاعة']],
  ['18022504031', 'Toys', 'kids', ['لعبة', 'مكعبات']], ['18022447031', 'SportsAndOutdoors', 'sports', ['رياضة', 'دمبل']],
  ['18021991031', 'HomeImprovement', 'home', ['شنيور', 'لمبة']], ['18022276031', 'OfficeProducts', 'books_office', ['قلم', 'كشكول', 'طابعة']],
  ['18017875031', 'Automotive', 'auto', ['سيارة', 'زيت محرك']], ['18022333031', 'PetSupplies', 'other', ['قطط', 'كلاب']],
  ['18019024031', 'Garden', 'home', ['حديقة', 'زرع']], ['18017808031', 'ArtsAndCrafts', 'other', ['الوان', 'خيط']],
  ['18022048031', 'Industrial', 'other', ['قفازات', 'لاصق']], ['18022219031', 'MusicalInstruments', 'other', ['جيتار', 'ميكروفون']]];
export const PLAN = DEPTS.flatMap(([node, index, cat, words]) => words.map(keywords => ({ node, index, cat, keywords })));
export const PER = 10, MAX_PAGES = 10;
export const first = () => ({ i: 0, band: -1, page: 1 });
export const request = c => { const p = PLAN[c.i], b = c.band >= 0 ? BANDS[c.band] : null;
  return { cat: p.cat, q: { keywords: p.keywords, searchIndex: p.index, browseNodeId: p.node, page: c.page, minPrice: b && b[0], maxPrice: b && b[1] } }; };
// بعد كل صفحة: لو القسم أكبر من اللي الـAPI بيوصله (١٠٠) نقسمه بشرايح السعر زي القديم، وإلا نكمّل الصفحات
export function next(c, got, total) {
  const nextPlan = () => ({ i: (c.i + 1) % PLAN.length, band: -1, page: 1, lap: c.i + 1 >= PLAN.length });
  if (c.band < 0 && c.page === 1 && total > PER * MAX_PAGES) return { i: c.i, band: 0, page: 1 };
  if (got >= PER && c.page < MAX_PAGES) return { i: c.i, band: c.band, page: c.page + 1 };
  return c.band >= 0 && c.band + 1 < BANDS.length ? { i: c.i, band: c.band + 1, page: 1 } : nextPlan();
}
const ACC = /جراب|كفر|غطاء|حافظة|اسكرينة|واقي|لاصقة|شاحن|كابل|كيبل|حامل|ستاند|سماعة|باور ?بانك|case|cover|protector|charger|cable|holder|stand|adapter|mount|strap|sleeve|\bbag\b|حقيبة|شنطة/i;
export function classify(cat, t) {
  t = t || '';
  if (cat === 'phones') return ACC.test(t) ? 'mobile_acc' : /تابلت|ايباد|آيباد|ipad|tablet/i.test(t) ? 'tablets'
    : /موبايل|هاتف|جوال|تليفون|iphone|galaxy|redmi|xiaomi|poco|oppo|realme|vivo|honor|infinix|tecno|nokia|motorola|phone/i.test(t) ? 'mobiles' : 'mobile_acc';
  if (cat === 'computers') return ACC.test(t) ? 'computer_acc' : /لابتوب|لاب توب|laptop|notebook|macbook|chromebook/i.test(t) ? 'laptops' : /تابلت|ايباد|ipad|tablet/i.test(t) ? 'tablets' : 'computer_acc';
  if (cat === 'tvs_node') return /تلفزيون|تليفزيون|شاشة|\btv\b|television|oled|qled/i.test(t) && !ACC.test(t) ? 'tvs' : 'electronics';
  return cat;
}
export const isBook = x => /^[0-9]{9}[0-9X]$/.test(x.asin || '') || /غلاف ورقي|غلاف مقوى|Paperback|Hardcover|Kindle|كيندل|\bISBN\b/i.test(x.title || '');
