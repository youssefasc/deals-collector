"""قاموس البحث في الموقع: كل مجموعة = أسامي نفس الحاجة (عربي/إنجليزي/عامية). «|» بين المجموعات و«،» بين الأسامي (الاسم ممكن يبقى كلمتين)."""
from en_ar import EN_AR
from matcher import SAME

# أكتر الحاجات اللي بتتكتب في البحث
MAIN = """ابيض، بيضا، white|اسود، سودا، black|احمر، حمرا، red|اخضر، خضرا، green|اصفر، صفرا، yellow|ازرق، زرقا، blue|لبن، حليب، milk|لبنه، labneh|جبنه، جبن، cheese|زبادي، زبادى، يوغورت، yogurt، yoghurt|رايب، rayeb|زبده، butter|سمن، سمنه، مسلي، ghee|قشطه، كريمه، cream|كريمه خفق، whipping cream|بيض، بيضه، egg، eggs
فراخ، دجاج، فرخه، فروج، chicken|لحم، لحمه، لحوم، meat، beef، بقري|كفته، kofta|برجر، بيرجر، همبرجر، burger|سجق، sausage، سوسيس|لانشون، luncheon، مرتديلا|هوت دوج، hot dog|كبده، كبد، liver|سمك، اسماك، fish|جمبري، روبيان، shrimp، shrimps|تونه، تونا، tuna|سالمون، سلمون، salmon|ديك رومي، turkey|بانيه، pane، panne|ناجتس، ناجت، nuggets، nugget|بط، بطه، duck
رز، ارز، rice|مكرونه، معكرونه، مكرونات، باستا، pasta، macaroni|اسباجتي، سباغيتي، سباجتي، اسباغيتي، spaghetti|شعريه، vermicelli|نودلز، اندومي، noodles، indomie|دقيق، طحين، flour|سكر، sugar|ملح، salt|زيت، زيوت، oil|زيت زيتون، olive oil|زيتون، olive، olives|خل، vinegar|صلصه، معجون طماطم، tomato paste|كاتشب، كاتشاب، كتشب، كتشاب، ketchup|مايونيز، مايونيس، mayonnaise، mayo|صوص، sauce|مرقه، مرق، stock، bouillon|شوربه، soup|فول سوداني، سوداني، peanut، peanuts|فول، fava|عدس، lentil، lentils|حمص، hummus، chickpeas|فاصوليا، beans|بسله، بازلاء، peas|ذره، corn، sweetcorn|طحينه، tahini|عسل، honey|عسل اسود، molasses|مربي، مربه، jam|حلاوه طحينيه، halawa|بهارات، توابل، spices|فلفل، pepper|كمون، cumin|قرفه، cinnamon
خبز، عيش، bread|توست، toast|كرواسون، كروسان، croissant|كيك، كيكه، cake|بسكويت، بسكوت، biscuit، biscuits|كوكيز، كوكي، cookies، cookie|ويفر، wafer، wafers|شوكولاته، شيكولاته، شكولاته، شوكلاته، شوكولاتا، شوكليت، شكلاته، شوكولا، chocolate|لبان، علكه، gum|حلوي، حلويات، بونبون، candy، sweets|شيبسي، شيبس، شبس، chips، chipsy، crisps|فشار، فيشار، popcorn|مكسرات، nuts|لوز، almond، almonds|كاجو، cashew|بندق، hazelnut، hazelnuts|فستق، pistachio|جوز هند، coconut|عين جمل، walnut، walnuts|ايس كريم، ايسكريم، ice cream، icecream|تمر، بلح، dates|شوفان، oats، oat|كورن فليكس، كورنفليكس، corn flakes، cornflakes|جرانولا، granola|جيلي، jelly|نوتيلا، نوتلا، nutella|بروتين، protein
مياه، ماء، ميه، مايه، water|عصير، عصاير، juice|شاي، tea|شاي اخضر، green tea|قهوه، بن، كوفي، coffee|نسكافيه، نيسكافيه، نسكافه، nescafe|كابتشينو، كابتشينو، كابوتشينو، cappuccino|كاكاو، cocoa|كوكاكولا، كوكا كولا، كوكا، coca cola، coke|بيبسي، pepsi|سبرايت، sprite|فانتا، fanta|ميرندا، mirinda|سفن اب، سفن، 7up، seven up|ريد بول، ريدبول، red bull، redbull|ستينج، sting|شويبس، schweppes|مشروب طاقه، energy drink|صودا، soda
طماطم، بندوره، tomato، tomatoes|بطاطس، potato، potatoes، fries|بصل، onion|ثوم، توم، garlic|خيار، cucumber|جزر، carrot، carrots|ليمون، lemon|برتقال، orange، oranges|تفاح، apple، apples|موز، banana، bananas|مانجو، مانجا، منجه، mango|فراوله، strawberry، strawberries|عنب، grape، grapes|بطيخ، watermelon|خوخ، peach|اناناس، pineapple|رمان، pomegranate|جوافه، guava|مشروم، mushroom، mushrooms|ملوخيه، molokhia|باميه، okra|سبانخ، spinach|خضار، خضروات، vegetable، vegetables|فاكهه، فواكه، fruit، fruits
حفاضات، حفاضه، حفاظات، حفاظه، diaper، diapers|بامبرز، بمبرز، pampers|مناديل، منديل، tissue، tissues|مناديل مبلله، wet wipes، wipes|ورق تواليت، مناديل تواليت، toilet paper، toilet roll، toilet tissue|فوط صحيه، فوطه صحيه، sanitary pads، pads|اولويز، الويز، always|شامبو، شمبو، shampoo|بلسم، conditioner|صابون، صابونه، soap|شاور جل، سايل استحمام، جل استحمام، shower gel، body wash|معجون اسنان، toothpaste|فرشه اسنان، فرشاه اسنان، toothbrush|مزيل عرق، ديودرنت، deodorant، antiperspirant|برفان، بارفان، برفيوم، عطر، عطور، perfume، parfum، edp، edt|كريم شعر، hair cream|واقي شمس، صن بلوك، sunscreen، sunblock|لوشن، lotion|سيروم، serum|غسول وجه، غسول بشره، face wash، facial wash، cleanser|ماكينه حلاقه، شفرات، razor، razors|مكياج، ميكب، makeup|روج، احمر شفاه، lipstick|ماسكرا، ماسكارا، mascara
مسحوق غسيل، مسحوق، detergent، washing powder، laundry powder|منعم ملابس، منعم اقمشه، منعم، fabric softener، softener|سايل اطباق، صابون مواعين، صابون اطباق، منظف اطباق، dishwashing، dish soap|كلور، مبيض، bleach|منظف ارضيات، floor cleaner|معطر جو، معطر، ملطف جو، air freshener، freshener|اكياس قمامه، اكياس زباله، garbage bags، trash bags|فويل، الومنيوم، foil|اسفنج، اسفنجه، sponge|مبيد حشري، بيروسول، pyrosol، raid، ريد
قطط، قطه، cat، cats|كلاب، كلب، dog، dogs|طعام قطط، اكل قطط، cat food|طعام كلاب، اكل كلاب، dog food|رمل قطط، cat litter|لبن اطفال، حليب اطفال، baby milk، infant formula|سيريلاك، cerelac
samsung، سامسونج، سامسونغ|iphone، ايفون|galaxy، جالاكسي، جالكسي، غالاكسي|xiaomi، شاومي|redmi، ريدمي|oppo، اوبو|realme، ريلمي، ريلمى|honor، هونر، اونر|huawei، هواوي|infinix، انفينكس، انفنكس|nokia، نوكيا|lenovo، لينوفو|dell، ديل|asus، اسوس|acer، ايسر|sony، سوني|laptop، لابتوب، لاب توب|tablet، تابلت|airpods، ايربودز|watch، ساعه|tv، شاشه، تلفزيون|charger، شاحن|cable، كابل، وصله شحن|case، جراب، كفر|headphones، headphone، headset، earphones، earbuds، سماعه، سماعات|power bank، باور بانك، باوربانك|playstation، بلايستيشن|mobile، phone، موبايل، هاتف، تليفون|blender، خلاط|kettle، غلايه، كاتل|iron، مكواه|air fryer، ايرفراير، قلايه هوائيه، قلايه|microwave، ميكروويف|vacuum، مكنسه|fridge، refrigerator، ثلاجه|washing machine، غساله|fan، مروحه|heater، دفايه، سخان
مراعي، almarai|جهينه، juhayna|لمار، lamar|دومتي، domty|بخيره، bekhero|عبور لاند، obour land|بيتي، beyti|دينا، dina|نستله، nestle|كادبوري، cadbury|جلاكسي، جالاكسي، galaxy|كيت كات، كيتكات، kitkat، kit kat|سنيكرز، سنكرز، snickers|تويكس، twix|مارس، mars|اوريو، oreo|مولتو، molto|تودو، todo|هوهوز، hohos|بيمبو، bimbo|تايجر، tiger|دوريتوس، دوريتو، doritos|تشيتوس، شيتوس، cheetos|برينجلز، pringles|هاينز، heinz|ماجي، maggi|كنور، knorr|فاين فودز، fine foods|ملكه، maleka، elmaleka، malika|ريجينا، regina|ضحي، doha، eldoha|ابو عوف، abu auf|امتنان، imtenan|ليبتون، lipton|عروسه، arosa، el arosa|احمد تي، ahmad tea|بونجورنو، bonjorno|كريستال، crystal|عافيه، afia|سلايت، slite|حلواني، halwani|اطياب، atyab|امريكانا، americana|كوكي، koki|فرج الله، faragalla|فيتراك، vitrac|حلوه، helwa
اريال، ariel|تايد، tide|برسيل، persil|اوكسي، oxi|داوني، downy|كومفورت، كمفورت، comfort|فيري، fairy|بريل، pril|كلوركس، clorox|ديتول، dettol|فينش، finish|جليد، glade|فاين، fine|بابيا، papia|زينه، zeina|مولفيكس، molfix|بيبي جوي، babyjoy، baby joy|هجيز، huggies|دوف، dove|لوكس، lux|نيفيا، nivea|صانسيلك، صن سيلك، sunsilk|بانتين، pantene|كلير، clear|هيد اند شولدرز، head shoulders|لوريال، loreal|جارنييه، garnier|فازلين، vaseline|ركسونا، ريكسونا، rexona|اكس، axe|كولجيت، colgate|سيجنال، signal|سنسوداين، sensodyne|جيليت، gillette|لورد، lord|كاريفري، كيرفري، carefree|جونسون، johnsons، johnson|فاتيكا، vatika|ايفا، eva"""
# مجموعات من قاموس المطابقة مش مناسبة للبحث (معناها أوسع من اللازم)
BAD = set("""خالي كامل نصف قطع chunks قطعه علبه عبوه حبوب شمع عين جوز فن مرح طبخ طهي cooking خفق دبس كراكرز مقرمشات سناكس سبلاش معطر فايق الترا شعيريه فطيره باتيه اقمشه
ملابس هوت ساخنه ريال real منعشه انتعاش فريش كب رول سلك مزيل معجون فرشاه فوط حلوي كورن مشروب sea سي مون moonlight تايم تيم عود هواء جو سوده لبان عسل فول رومي تفاح مطبوخ
top توب sun سن صن low high قليل عالي leaves ورق حلوه محلاه sweet good جود good سايل غسيل مواعين غساله غسول بقري""".split())
SKIP_EN = set("""peanut peanuts turkey molasses cupcake cider wrap acne toothbrush toothpaste deodorant remover comb bases base skim skimmed free fat plain half semi extra processed cooked cereal pads towels towel
can box pack bottle piece pieces refill pound dish spread old walnut coconut wax litter anti lip air scouring crust hot shells soft veg elbow twist flavored flavoured hot\u0020dog powdered walnut ground""".split())


def groups(aliases=()):
    G = [[x.strip() for x in g.split("،") if x.strip()] for g in MAIN.replace("\n", "|").split("|")]
    covered = {w for g in G for w in g}
    rev = {}
    for en, ar in EN_AR.items():
        if en in SKIP_EN or ar in BAD or en in covered:
            continue
        rev.setdefault(ar, set()).add(en)
    G += [[ar, *sorted(e)] for ar, e in rev.items()]
    seen = set()
    for gs in SAME.values():
        for g in gs:
            if g in seen or any(w in BAD for w in g.split()):
                continue
            seen.add(g); G.append(g.split())
    # الماركات عربي/إنجليزي من بيانات بريد فاست
    br = {}
    for a in aliases:
        e, r = (a["brand_en"] or "").strip().lower(), (a["brand_ar"] or "").strip()
        if len(e) >= 3 and len(r) >= 3 and len(e.split()) <= 3 and len(r.split()) <= 3 and e not in ("breadfast",):
            br[(e, r)] = br.get((e, r), 0) + 1
    G += [[e, r] for (e, r) in br]
    return G
