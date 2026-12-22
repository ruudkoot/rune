(* Curated multi-language stopword lists for 32 languages (docs/plans/lib/nlp.md, M4).
   Internal demand-loaded data module for `NlpSegment`; not exported directly.

   Area: Machine learning, NLP, and vision *)
structure NlpStopwordsData =
struct
  val supportedLanguages : string list = [
    "ar", "bg", "ca", "cs", "da", "de", "el", "en",
    "es", "et", "fa", "fi", "fr", "he", "hi", "hu",
    "id", "it", "ja", "ko", "nl", "no", "pl", "pt",
    "ro", "ru", "sk", "sv", "tr", "uk", "vi", "zh"
  ]

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cell = ref NONE
    in
      fn () =>
        case !cell of
          SOME v => v
        | NONE => let val v = build () in cell := SOME v; v end
    end

  fun splitSpaces (s : string) : string list =
    String.tokens (fn c => c = #" ") s

  fun lowerFold (s : string) : string = CaseFold.toLowerString s

  val buildData : unit -> (string list * StringSet.set) StringMap.map =
    once (fn () =>
      let
        val raw : (string * string) list = [
          ("ar", "\217\129\217\138 \217\133\217\134 \216\185\217\132\217\137 \216\165\217\
                 \\132\217\137 \216\185\217\134 \217\133\216\185 \217\135\216\176\216\167 \
                 \\217\135\216\176\217\135 \216\176\217\132\217\131 \216\170\217\132\217\131\
                 \ \216\167\217\132\216\170\217\138 \216\167\217\132\216\176\217\138 \216\
                 \\167\217\132\216\176\217\138\217\134 \217\133\216\167 \217\132\216\167 \
                 \\217\132\217\133 \217\132\217\134 \216\165\217\134 \216\163\217\134 \216\
                 \\163\217\136 \216\171\217\133 \216\173\216\170\217\137 \217\130\216\175 \
                 \\217\131\216\167\217\134 \217\131\216\167\217\134\216\170 \217\138\217\131\
                 \\217\136\217\134 \217\135\217\136 \217\135\217\138 \217\135\217\133 \216\
                 \\163\217\134\216\167 \217\134\216\173\217\134 \216\163\217\134\216\170 \
                 \\217\131\217\133\216\167 \217\132\217\131\217\134 \216\168\217\132 \216\
                 \\165\216\176\216\167 \216\173\217\138\216\171 \217\131\217\132 \216\168\
                 \\216\185\216\182 \216\168\217\138\217\134"),
          ("bg", "\208\184 \208\178 \208\189\208\176 \208\180\208\176 \209\129\208\181 \208\
                 \\183\208\176 \208\190\209\130 \208\191\208\190 \209\129 \208\180\208\190 \
                 \\209\135\208\181 \208\189\208\181 \208\181 \209\129\208\176 \208\177\208\
                 \\184 \209\137\208\181 \208\176 \208\189\208\190 \208\184\208\187\208\184 \
                 \\208\176\208\186\208\190 \208\186\208\176\209\130\208\190 \208\191\209\128\
                 \\208\184 \208\189\208\176\208\180 \208\191\208\190\208\180 \208\191\209\
                 \\128\208\181\208\180 \209\129\208\187\208\181\208\180 \208\188\208\181\208\
                 \\182\208\180\209\131 \208\191\209\128\208\181\208\183 \208\186\209\138\208\
                 \\188 \208\177\208\181\208\183 \209\129\208\176\208\188\208\190 \208\188\
                 \\208\189\208\190\208\179\208\190 \208\189\208\176\208\185 \208\176\208\183\
                 \ \209\130\208\184 \209\130\208\190\208\185 \209\130\209\143 \209\130\208\
                 \\190 \208\189\208\184\208\181 \208\178\208\184\208\181 \209\130\208\181"),
          ("ca", "el la els les un una uns unes de del dels al als a amb en per perqu\195\
                 \\168 i o ni que qui qu\195\168 qual on quan com molt poc m\195\169s menys \
                 \tot tota tots algun cap cada altres meu teu seu nostre vostre jo tu ell el\
                 \la nosaltres vosaltres ells \195\169s s\195\179n era ser estar va he ha he\
                 \m han tenir fer poder no s\195\173 tamb\195\169 ja mai sempre ara"),
          ("cs", "a i nebo ale v\197\161ak proto \197\190e aby kdy\197\190 proto\197\190e ne\
                 \\197\190 jak jako co kdo kter\195\189 kter\195\161 kter\195\169 kde kam kd\
                 \y pro\196\141 j\195\161 ty on ona ono my vy oni se si m\196\155 mi t\196\
                 \\155 ti ho mu j\195\173 n\195\161s n\195\161m v\195\161s je jim m\197\175j\
                 \ tv\197\175j jeho jej\195\173 n\195\161\197\161 v\195\161\197\161 tento te\
                 \n ta to ka\197\190d\195\189 v na do z ze k ke s o u po pro p\197\153ed za \
                 \nad pod mezi p\197\153i bez proti b\195\189t jsem jsi jsme jste jsou byl b\
                 \udu m\195\173t m\195\161m ne ano tak u\197\190 je\197\161t\196\155"),
          ("da", "og i at en et den det de der som p\195\165 med til af for ikke om men s\
                 \\195\165 ved fra ud ind op ned over under efter f\195\184r gennem mellem m\
                 \od uden n\195\165r hvor hvordan hvorfor hvem hvad jeg du han hun vi mig di\
                 \g ham hende os jer dem min din sin vores deres denne dette disse alle hver\
                 \ ingen nogen mange mere meget kun ogs\195\165 nu her v\195\166re er var bl\
                 \ive have har kunne kan ville skulle skal"),
          ("de", "der die das ein eine einer eines einem einen und oder aber denn sondern do\
                 \ch jedoch weil da obwohl ob als wenn wie wo wann warum welche was wer wem \
                 \wen ich du er sie es wir ihr mein dein sein unser euer mir mich dir dich i\
                 \hm ihn uns euch sich man alle alles jeder kein keine einige viele wenige m\
                 \ehr sehr viel nicht nichts nie immer oft jetzt hier dort mit ohne f\195\
                 \\188r gegen durch um \195\188ber unter auf an in aus bei nach von zu zum z\
                 \ur vor hinter neben zwischen w\195\164hrend wegen ist sind war werden wird\
                 \ wurde haben hat hatte k\195\182nnen kann m\195\188ssen muss wollen will s\
                 \ollen soll d\195\188rfen darf auch noch schon erst nur"),
          ("el", "\206\191 \206\183 \207\132\206\191 \206\191\206\185 \207\132\206\177 \207\
                 \\132\206\191\207\133 \207\132\206\183\207\130 \207\132\207\137\206\189 \
                 \\207\132\206\191\206\189 \207\132\206\183\206\189 \207\132\206\191\207\133\
                 \\207\130 \207\132\206\185\207\130 \206\173\206\189\206\177 \206\188\206\
                 \\185\206\177 \206\173\206\189\206\177\207\130 \206\177\207\128\207\140 \
                 \\207\131\206\181 \206\188\206\181 \206\179\206\185\206\177 \207\128\207\
                 \\129\206\191\207\130 \206\186\206\177\207\132\206\172 \206\188\206\181\207\
                 \\132\206\172 \207\128\206\177\207\129\206\172 \206\180\206\185\206\172 \
                 \\206\181\207\128\206\175 \207\131\207\133\206\189 \206\186\206\177\206\185\
                 \ \206\174 \206\177\206\187\206\187\206\172 \207\140\206\188\207\137\207\
                 \\130 \206\180\206\185\207\140\207\132\206\185 \206\179\206\185\206\177\207\
                 \\132\206\175 \206\177\206\189 \207\140\207\132\206\177\206\189 \206\186\
                 \\206\177\206\184\207\142\207\130 \206\181\206\189\207\142 \207\128\207\129\
                 \\206\185\206\189 \206\188\206\173\207\135\207\129\206\185 \207\128\206\191\
                 \\207\133 \207\140\207\132\206\185 \207\128\207\137\207\130 \207\132\206\
                 \\175 \207\128\206\191\206\185\206\191\207\130 \207\128\206\191\207\141 \
                 \\207\128\207\140\207\132\206\181"),
          ("en", "a about above after again against all am an and any are as at be because b\
                 \een before being below between both but by can could did do does doing dow\
                 \n during each few for from further had has have having he her here hers he\
                 \rself him himself his how i if in into is it its itself just let me more m\
                 \ost my myself no nor not now of off on once only or other ought our ours o\
                 \urselves out over own same she should so some such than that the their the\
                 \irs them themselves then there these they this those through to too under \
                 \until up very was we were what when where which while who whom why will wi\
                 \th would you your yours yourself yourselves"),
          ("es", "el la los las un una unos unas lo al del de en por para con sin sobre bajo\
                 \ entre hacia hasta desde durante contra tras a ante e o u ni pero sino mas\
                 \ aunque porque pues como cuando donde mientras si que quien quienes cual y\
                 \o t\195\186 \195\169l ella nosotros vosotros ustedes ellos me te se nos os\
                 \ le les mi tu su nuestro este esta estos esto ese esa esos eso aquel todo \
                 \toda todos alg\195\186n alguien algo ning\195\186n nadie nada otro mucho p\
                 \oco m\195\161s menos muy tan s\195\173 no tambi\195\169n nunca siempre ya \
                 \ahora antes despu\195\169s aqu\195\173 all\195\173 ser soy eres es somos s\
                 \on era fue estar estoy est\195\161 haber he ha hemos han tener hacer poder"),
          ("et", "ja ning v\195\181i aga kuid vaid et sest kuna kui nagu siis nii see too ne\
                 \ed kes mis ma sa ta me te nad mu su oma mind sind teda meid teid neid k\
                 \\195\181ik iga m\195\181ni mitte pole ei ole olen oled on olid oli olla sa\
                 \ama v\195\181ima pidama siin seal n\195\188\195\188d t\195\164na enne p\
                 \\195\164rast \195\188le all peal sees ees taga vahel l\195\164bi vastu koo\
                 \s v\195\164ga palju v\195\164he"),
          ("fa", "\217\136 \216\175\216\177 \216\168\217\135 \216\167\216\178 \218\169\217\
                 \\135 \216\168\216\167 \216\168\216\177\216\167\219\140 \216\170\216\167 \
                 \\216\168\216\177 \217\190\216\179 \217\190\219\140\216\180 \216\178\219\
                 \\140\216\177 \216\177\217\136\219\140 \217\133\219\140\216\167\217\134 \
                 \\216\168\219\140\217\134 \218\134\217\136\217\134 \216\167\218\175\216\177\
                 \ \216\167\217\133\216\167 \217\136\217\132\219\140 \219\140\216\167 \217\
                 \\135\217\133 \217\134\219\140\216\178 \217\129\217\130\216\183 \216\170\
                 \\217\134\217\135\216\167 \216\174\219\140\217\132\219\140 \216\168\216\179\
                 \\219\140\216\167\216\177 \218\169\217\133 \216\178\219\140\216\167\216\175\
                 \ \217\135\217\133\217\135 \217\135\216\177 \217\135\219\140\218\134 \218\
                 \\134\217\134\216\175 \218\134\217\135 \218\169\219\140 \218\169\216\172\
                 \\216\167 \218\134\216\177\216\167 \217\133\217\134 \216\170\217\136 \216\
                 \\167\217\136 \217\133\216\167 \216\180\217\133\216\167 \216\162\217\134\
                 \\217\135\216\167 \216\174\217\136\216\175 \216\167\219\140\217\134 \216\
                 \\162\217\134"),
          ("fi", "ja sek\195\164 tai vai mutta vaan ett\195\164 kun jos koska vaikka kuin ni\
                 \in siis eli my\195\182s eik\195\164 en et ei emme ette eiv\195\164t min\
                 \\195\164 sin\195\164 h\195\164n me te he t\195\164m\195\164 tuo se n\195\
                 \\164m\195\164 nuo ne joka jotka mik\195\164 kuka miss\195\164 mist\195\164\
                 \ mihin milloin miten miksi minun sinun h\195\164nen meid\195\164n teid\195\
                 \\164n heid\195\164n olen olet on olemme olette ovat oli olla voin voi pit\
                 \\195\164\195\164 nyt t\195\164\195\164ll\195\164 siell\195\164 aina jo vai\
                 \n kaikki joku muu sama paljon v\195\164h\195\164n"),
          ("fr", "le la les un une des du de d l au aux \195\160 en dans sur sous devant der\
                 \ri\195\168re entre chez par pour avec sans contre vers depuis pendant avan\
                 \t apr\195\168s selon malgr\195\169 et ou mais donc or ni car que qui quoi \
                 \dont o\195\185 quand comme si parce lorsque bien je tu il elle on nous vou\
                 \s ils elles me te se lui leur y moi toi mon ma mes ton ta tes son sa ses n\
                 \otre nos votre vos ce cet cette ces ceci cela \195\167a celui celle tout t\
                 \ous chaque aucun autre m\195\170me plusieurs beaucoup peu tr\195\168s trop\
                 \ plus moins aussi encore d\195\169j\195\160 toujours jamais maintenant ici\
                 \ l\195\160 oui non ne pas \195\170tre suis es est sommes \195\170tes sont \
                 \\195\169tait fut avoir ai as a avons avez"),
          ("he", "\215\144\215\170 \215\169\215\156 \215\162\215\156 \215\144\215\156 \215\
                 \\158\215\159 \215\162\215\157 \215\144\215\149 \215\149\215\146\215\157 \
                 \\215\155\215\153 \215\144\215\157 \215\144\215\145\215\156 \215\144\215\
                 \\154 \215\168\215\167 \215\162\215\149\215\147 \215\155\215\145\215\168 \
                 \\215\156\215\144 \215\155\215\159 \215\144\215\153\215\159 \215\153\215\
                 \\169 \215\148\215\153\215\148 \215\148\215\153\215\170\215\148 \215\148\
                 \\215\153\215\149 \215\153\215\148\215\153\215\148 \215\156\215\148\215\153\
                 \\215\149\215\170 \215\144\215\160\215\153 \215\144\215\170\215\148 \215\
                 \\148\215\149\215\144 \215\148\215\153\215\144 \215\144\215\160\215\151\215\
                 \\160\215\149 \215\144\215\170\215\157 \215\148\215\157 \215\148\215\159 \
                 \\215\156\215\153 \215\156\215\154 \215\156\215\149 \215\156\215\148 \215\
                 \\156\215\160\215\149 \215\156\215\155\215\157 \215\156\215\148\215\157 \
                 \\215\169\215\156\215\153 \215\169\215\156\215\154 \215\169\215\156\215\149\
                 \ \215\169\215\156\215\148 \215\169\215\156\215\160\215\149 \215\150\215\
                 \\148"),
          ("hi", "\224\164\148\224\164\176 \224\164\175\224\164\190 \224\164\178\224\165\135\
                 \\224\164\149\224\164\191\224\164\168 \224\164\170\224\164\176 \224\164\149\
                 \\224\164\191 \224\164\149\224\165\141\224\164\175\224\165\139\224\164\130\
                 \\224\164\149\224\164\191 \224\164\175\224\164\166\224\164\191 \224\164\133\
                 \\224\164\151\224\164\176 \224\164\164\224\165\139 \224\164\173\224\165\128\
                 \ \224\164\185\224\165\128 \224\164\168 \224\164\168\224\164\185\224\165\
                 \\128\224\164\130 \224\164\174\224\165\135\224\164\130 \224\164\184\224\165\
                 \\135 \224\164\149\224\165\139 \224\164\149\224\165\135 \224\164\149\224\
                 \\164\190 \224\164\149\224\165\128 \224\164\178\224\164\191\224\164\143 \
                 \\224\164\184\224\164\190\224\164\165 \224\164\164\224\164\149 \224\164\172\
                 \\224\165\128\224\164\154 \224\164\138\224\164\170\224\164\176 \224\164\168\
                 \\224\165\128\224\164\154\224\165\135 \224\164\170\224\164\185\224\164\178\
                 \\224\165\135 \224\164\172\224\164\190\224\164\166 \224\164\156\224\164\172\
                 \ \224\164\164\224\164\172 \224\164\175\224\164\185\224\164\190\224\164\129\
                 \ \224\164\181\224\164\185\224\164\190\224\164\129 \224\164\149\224\164\185\
                 \\224\164\190\224\164\129 \224\164\149\224\165\136\224\164\184\224\165\135 \
                 \\224\164\149\224\165\141\224\164\175\224\165\139\224\164\130 \224\164\149\
                 \\224\165\140\224\164\168 \224\164\149\224\165\141\224\164\175\224\164\190 \
                 \\224\164\149\224\165\129\224\164\155 \224\164\149\224\165\139\224\164\136 \
                 \\224\164\184\224\164\172 \224\164\185\224\164\176 \224\164\133\224\164\170\
                 \\224\164\168\224\164\190 \224\164\174\224\165\136\224\164\130 \224\164\164\
                 \\224\165\129\224\164\174 \224\164\134\224\164\170 \224\164\181\224\164\185"),
          ("hu", "a az egy \195\169s vagy de hanem mert hogy ha mint mikor ahol mi\195\169rt\
                 \ hogyan ki mi aki amely ami \195\169n te \197\145 ti \197\145k nekem neked\
                 \ neki nek\195\188nk nekik ez ezek azok itt ott most m\195\161r m\195\169g \
                 \mindig soha nagyon kev\195\169s sok t\195\182bb minden semmi m\195\161s sa\
                 \j\195\161t van vagyok vagyunk vannak volt lesz nincs nem ne igen be fel le\
                 \ \195\161t el meg alatt felett el\197\145tt m\195\182g\195\182tt mellett k\
                 \\195\182z\195\182tt n\195\169lk\195\188l"),
          ("id", "dan atau tetapi namun karena sebab jika kalau bila ketika saat sementara s\
                 \ebelum sesudah sejak selama hingga agar bahwa yang ini itu sini situ sana \
                 \saya aku kamu anda dia ia kami kita mereka semua setiap seluruh beberapa b\
                 \anyak sedikit tidak bukan belum sudah telah sedang akan masih pernah selal\
                 \u sekarang sangat paling lebih kurang hanya saja pun juga di ke dari pada \
                 \dalam atas bawah antara oleh untuk bagi dengan tanpa siapa apa mana kapan \
                 \mengapa bagaimana adalah menjadi ada bisa harus"),
          ("it", "il lo la i gli le un uno una di del dello della dei degli delle a al allo \
                 \alla ai agli alle da dal dallo dalla dai dagli dalle in nel nello nella ne\
                 \i negli nelle con col su sul sulla sui sulle per tra fra e ed o ma per\195\
                 \\178 anzi quindi dunque perch\195\169 poich\195\169 se quando mentre dove \
                 \come quanto quale chi che cui io tu lui lei noi voi loro mi ti ci vi si ne\
                 \ mio tuo suo nostro vostro questo questa questi queste quello quella quell\
                 \i quelle tutto tutti ogni qualche nessuno niente altro stesso molto poco t\
                 \anto troppo pi\195\185 meno cos\195\172 anche ancora gi\195\160 mai sempre\
                 \ ora qui qua l\195\172 l\195\160 prima dopo sopra sotto dentro fuori senza\
                 \ contro essere sono sei \195\168"),
          ("ja", "\227\129\174 \227\129\171 \227\129\175 \227\130\146 \227\129\159 \227\129\
                 \\140 \227\129\167 \227\129\166 \227\129\168 \227\129\151 \227\130\140 \227\
                 \\129\149 \227\129\130\227\130\139 \227\129\132\227\130\139 \227\130\130 \
                 \\227\129\153\227\130\139 \227\129\139\227\130\137 \227\129\170 \227\129\
                 \\147\227\129\168 \227\129\168\227\129\151\227\129\166 \227\129\132 \227\
                 \\130\132 \227\130\140\227\130\139 \227\129\170\227\129\169 \227\129\170\
                 \\227\129\163 \227\129\170\227\129\132 \227\129\147\227\129\174 \227\129\
                 \\159\227\130\129 \227\129\157\227\129\174 \227\130\136\227\129\134 \227\
                 \\129\190\227\129\159 \227\130\130\227\129\174 \227\129\168\227\129\132\227\
                 \\129\134 \227\129\130\227\130\138 \227\129\190\227\129\167 \227\129\170\
                 \\227\130\139 \227\129\184 \227\129\139 \227\129\160 \227\129\147\227\130\
                 \\140 \227\130\136\227\130\138 \227\129\190\227\129\153 \227\129\167\227\
                 \\129\153 \227\129\167\227\129\141 \227\129\170\227\129\143"),
          ("ko", "\236\157\180 \234\183\184 \236\160\128 \234\178\131 \236\136\152 \235\147\
                 \\177 \235\147\164 \235\176\143 \236\151\144\236\132\156 \236\156\188\235\
                 \\161\156 \235\161\156 \236\153\128 \234\179\188 \236\157\132 \235\165\188 \
                 \\236\157\128 \235\138\148 \234\176\128 \236\151\144 \236\157\152 \235\143\
                 \\132 \235\167\140 \234\185\140\236\167\128 \235\182\128\237\132\176 \235\
                 \\179\180\235\139\164 \236\178\152\235\159\188 \234\176\153\236\157\180 \
                 \\235\167\140\237\129\188 \235\149\140\235\172\184\236\151\144 \236\156\132\
                 \\237\149\180 \235\140\128\237\149\156 \235\130\152 \235\132\136 \236\154\
                 \\176\235\166\172 \234\183\184\235\147\164 \236\157\180\234\178\131 \234\
                 \\183\184\234\178\131 \236\160\128\234\178\131 \236\151\172\234\184\176 \
                 \\234\177\176\234\184\176 \236\160\128\234\184\176 \236\150\180\235\148\148\
                 \ \236\150\184\236\160\156 \235\136\132\234\181\172 \235\172\180\236\151\
                 \\135"),
          ("nl", "de het een en of maar want dus toch echter omdat hoewel als indien wanneer\
                 \ toen terwijl voordat nadat totdat sinds zoals dat die dit deze wie wat we\
                 \lke welk waar waarom hoe hoeveel ik je jij u hij zij ze wij we jullie hen \
                 \hun mij me jou hem haar ons zich mijn jouw uw zijn onze alle alles elk elk\
                 \e ieder geen niets niemand ooit nooit altijd vaak soms nu hier daar naar v\
                 \an uit in op aan bij met zonder voor tegen door om over onder boven achter\
                 \ naast tussen tijdens ben bent is was waren geweest worden wordt werd hebb\
                 \en heb hebt heeft had hadden kunnen kan zullen zal moeten moet mogen mag w\
                 \illen wil doen doet gaan ga komen kom zeggen zeg ook nog al"),
          ("no", "og i jeg det at en et den til er som p\195\165 de med han av ikke der s\
                 \\195\165 var meg seg men ett har om vi min mitt ha hadde hun n\195\165 ove\
                 \r da ved fra du ut sin dem oss opp man kan hans hvor eller hva skal selv h\
                 \er alle vil bli noen noe skulle kunne dere n\195\165r v\195\166re kom anne\
                 \t andre denne dette disse hvilken hvilke hvem hvorfor hvordan etter under \
                 \mellom mot uten gjennom innen blant fordi dersom hvis mens siden f\195\184\
                 \r ogs\195\165 bare kun allerede enn\195\165 alltid aldri ofte v\195\166rt \
                 \blir ble ville m\195\165tte m\195\165 gj\195\184re sige g\195\165 f\195\
                 \\165 ta komme se"),
          ("pl", "i w na z do o a \197\188e si\196\153 nie to jest s\196\133 by\196\135 by\
                 \\197\130 by\197\130a by\197\130o byli b\196\153d\196\153 b\196\153dzie mie\
                 \\196\135 mam ma maj\196\133 mia\197\130 od po za przez przy dla przed nad \
                 \pod mi\196\153dzy bez wok\195\179\197\130 podczas wed\197\130ug mimo dzi\
                 \\196\153ki przeciwko jako jak gdy kiedy je\197\155li poniewa\197\188 bo ab\
                 \y \197\188eby chocia\197\188 lecz ale jednak wi\196\153c zatem dlatego alb\
                 \o lub czy ani te\197\188 r\195\179wnie\197\188 tak\197\188e oraz jeszcze j\
                 \u\197\188 teraz wtedy tutaj tam zawsze nigdy cz\196\153sto bardzo ma\197\
                 \\130o du\197\188o wi\196\153cej mniej ka\197\188dy wszyscy wszystko \197\
                 \\188aden nikt nic kto\197\155 co\197\155 ten ta ci te m\195\179j tw\195\
                 \\179j jego jej nasz wasz ich ja ty on ona ono my wy oni mnie mi ci\196\153\
                 \ go mu j\196\133 nas nam was wam im nich siebie sobie sw\195\179j kto kogo\
                 \ co czego kt\195\179ry kt\195\179ra kt\195\179re jaki"),
          ("pt", "o a os as um uma uns umas de do da dos das em no na nos nas por pelo pela \
                 \pelos pelas para com sem sob sobre entre at\195\169 desde durante contra a\
                 \p\195\179s e ou mas por\195\169m contudo todavia portanto logo pois porque\
                 \ como quando onde enquanto se que quem qual cujo quanto eu tu voc\195\170 \
                 \ele ela n\195\179s v\195\179s voc\195\170s eles elas me te vos lhe lhes mi\
                 \m ti si meu minha meus minhas teu tua seu sua nosso nossa este esta isto e\
                 \sse essa isso aquele aquela aquilo todo toda todos algum algu\195\169m alg\
                 \o nenhum ningu\195\169m nada outro mesmo muito pouco tanto mais menos bem \
                 \mal j\195\161 ainda sempre nunca tamb\195\169m n\195\163o sim agora antes \
                 \depois aqui ali l\195\161 ser sou \195\169 somos s\195\163o era foi estar"),
          ("ro", "\200\153i \195\174n la de cu pe din pentru ca s\196\131 nu o un una unii u\
                 \nele cel cea cei cele al a ai ale lui ei lor meu mea t\196\131u ta s\196\
                 \\131u sa nostru vostru eu tu el ea noi voi ele m\196\131 te \195\174l ne v\
                 \\196\131 \195\174i le mi se cine ce care c\195\162t unde c\195\162nd cum d\
                 \ac\196\131 de\200\153i deoarece fiindc\196\131 \195\174ns\196\131 dar ci s\
                 \au ori nici deci astfel acest aceast\196\131 ace\200\153ti acela tot toat\
                 \\196\131 to\200\155i fiecare orice nimeni nimic ceva alt mult pu\200\155in\
                 \ mai foarte prea deja \195\174nc\196\131 mereu \195\174ntotdeauna niciodat\
                 \\196\131 acum aici acolo \195\174nainte dup\196\131 peste sub l\195\162ng\
                 \\196\131 \195\174ntre f\196\131r\196\131 c\196\131tre spre despre asupra \
                 \\195\174mpotriva fi sunt e\200\153ti este suntem eram fost avea am are ave\
                 \m face vrea poate trebuie da"),
          ("ru", "\208\184 \208\178 \208\178\208\190 \208\189\208\181 \209\135\209\130\208\
                 \\190 \208\190\208\189 \208\189\208\176 \209\143 \209\129 \209\129\208\190 \
                 \\208\186\208\176\208\186 \208\176 \209\130\208\190 \208\178\209\129\208\
                 \\181 \208\190\208\189\208\176 \209\130\208\176\208\186 \208\181\208\179\
                 \\208\190 \208\189\208\190 \208\180\208\176 \209\130\209\139 \208\186 \209\
                 \\131 \208\182\208\181 \208\178\209\139 \208\183\208\176 \208\177\209\139 \
                 \\208\191\208\190 \209\130\208\190\208\187\209\140\208\186\208\190 \208\181\
                 \\208\181 \208\188\208\189\208\181 \208\177\209\139\208\187\208\190 \208\
                 \\178\208\190\209\130 \208\190\209\130 \208\188\208\181\208\189\209\143 \
                 \\208\181\209\137\208\181 \208\189\208\181\209\130 \208\190 \208\184\208\
                 \\183 \208\181\208\188\209\131 \209\130\208\181\208\191\208\181\209\128\209\
                 \\140 \208\186\208\190\208\179\208\180\208\176 \208\180\208\176\208\182\208\
                 \\181 \208\189\209\131 \208\187\208\184 \208\181\209\129\208\187\208\184"),
          ("sk", "a i alebo ale v\197\161ak preto \197\190e aby ke\196\143 ak preto\197\190e\
                 \ hoci ne\197\190 ako \196\141o kto ktor\195\189 ktor\195\161 ktor\195\169 \
                 \kde kam kedy pre\196\141o ko\196\190ko ak\195\189 ja ty on ona ono my vy o\
                 \ni sa si ma m\197\136a mi \197\165a ti ho mu jej n\195\161s n\195\161m v\
                 \\195\161s v\195\161m ich im nich m\195\180j tvoj jeho n\195\161\197\161 v\
                 \\195\161\197\161 tento t\195\161to toto ten t\195\161 to t\195\173 tie ka\
                 \\197\190d\195\189 v\197\161etci \197\190iadny niektor\195\189 in\195\189 s\
                 \\195\161m v na do z zo k ku s so o u po pre pred za nad pod medzi cez pri \
                 \bez proti kv\195\180li okolo pod\196\190a po\196\141as okrem by\197\165 so\
                 \m je sme ste s\195\186 bol bola bolo boli budem bude budeme bud\195\186 ma\
                 \\197\165 m\195\161m m\195\161\197\161 m\195\161 m\195\161me maj\195\186 ma\
                 \l nie \195\161no tak teda u\197\190 e\197\161te st\195\161le v\197\190dy n\
                 \ikdy \196\141asto teraz"),
          ("sv", "och i att en ett det som p\195\165 \195\164r av f\195\182r med till den ha\
                 \r de inte om s\195\165 han men var jag sig fr\195\165n vi du kan man n\195\
                 \\164r \195\165r hon under eller d\195\164r nu ut vid efter upp skulle vara\
                 \ mot min mitt mina din ditt dina sin sitt sina v\195\165r v\195\165rt v\
                 \\195\165ra er ert era deras mig dig honom henne oss dem denne denna detta \
                 \dessa vilken vilket vilka vad vem varf\195\182r hur alla allt varje ingen \
                 \inget inga n\195\165gon n\195\165got n\195\165gra m\195\165nga f\195\165 m\
                 \er mest mycket lite helt bara endast ocks\195\165 redan \195\164nnu alltid\
                 \ aldrig ofta ibland h\195\164r d\195\165 sedan innan medan eftersom fast\
                 \\195\164n \195\164n genom \195\182ver bland mellan utan omkring enligt bli\
                 \ blir blev ha hade kunna kunde vilja skola m\195\165ste g\195\182ra s\195\
                 \\164ga g\195\165 komma"),
          ("tr", "ve ile veya ya da ama fakat ancak lakin \195\167\195\188nk\195\188 zira e\
                 \\196\159er ise ki de m\196\177 mi mu m\195\188 bu \197\159u o bunlar \197\
                 \\159unlar onlar ben sen biz siz benim senin onun bizim sizin bana sana ona\
                 \ bize size beni seni onu bizi sizi hep hepsi kimse hi\195\167bir \197\159e\
                 \y bir \195\167ok az daha en pek kadar gibi g\195\182re i\195\167in \195\
                 \\188zere kar\197\159\196\177 ra\196\159men dolay\196\177 hakk\196\177nda i\
                 \\195\167inde d\196\177\197\159\196\177nda alt\196\177nda \195\188st\195\
                 \\188nde sonra \195\182nce \197\159imdi hala art\196\177k hen\195\188z daim\
                 \a bazen asla hi\195\167 evet hay\196\177r de\196\159il var yok olmak olur \
                 \oldu yapmak etti bilmek istemek gerek nas\196\177l neden ni\195\167in ne z\
                 \aman nerede kim hangi ka\195\167"),
          ("uk", "\209\150 \208\185 \209\130\208\176 \208\176\208\177\208\190 \208\176\208\
                 \\187\208\181 \208\191\209\128\208\190\209\130\208\181 \208\190\208\180\208\
                 \\189\208\176\208\186 \208\177\208\190 \209\130\208\190\208\188\209\131 \
                 \\209\137\208\190 \209\137\208\190\208\177 \209\143\208\186\208\177\208\184\
                 \ \208\186\208\190\208\187\208\184 \209\143\208\186\209\137\208\190 \209\
                 \\133\208\190\209\135\208\176 \208\189\209\150\208\182 \209\143\208\186 \
                 \\209\133\209\130\208\190 \209\143\208\186\208\184\208\185 \209\143\208\186\
                 \\208\176 \209\143\208\186\208\181 \209\135\208\184\208\185 \208\180\208\
                 \\181 \208\186\209\131\208\180\208\184 \208\183\208\178\209\150\208\180\208\
                 \\186\208\184 \209\135\208\190\208\188\209\131 \209\129\208\186\209\150\208\
                 \\187\209\140\208\186\208\184 \209\143 \209\130\208\184 \208\178\209\150\
                 \\208\189 \208\178\208\190\208\189\208\176 \208\178\208\190\208\189\208\190\
                 \ \208\188\208\184 \208\178\208\184 \208\178\208\190\208\189\208\184 \208\
                 \\188\208\181\208\189\208\181 \208\188\208\181\208\189\209\150 \209\130\208\
                 \\181\208\177\208\181 \209\130\208\190\208\177\209\150 \208\185\208\190\208\
                 \\179\208\190 \208\185\208\190\208\188\209\131 \209\151\209\151 \208\189\
                 \\208\176\209\129 \208\189\208\176\208\188 \208\178\208\176\209\129"),
          ("vi", "v\195\160 ho\225\186\183c nh\198\176ng m\195\160 v\195\172 n\195\170n n\
                 \\225\186\191u th\195\172 l\195\160 c\195\179 kh\195\180ng ch\198\176a ch\
                 \\225\186\179ng \196\145\195\163 \196\145ang s\225\186\189 t\225\187\171ng \
                 \v\225\186\171n c\195\178n c\197\169ng \196\145\225\187\129u ch\225\187\137\
                 \ m\225\187\155i r\225\186\165t qu\195\161 l\225\186\175m h\198\161n nh\225\
                 \\186\165t nhi\225\187\129u \195\173t m\225\187\141i m\225\187\151i t\225\
                 \\186\165t c\225\186\163 v\195\160i m\225\187\153t nh\225\187\175ng c\195\
                 \\161c c\195\161i ng\198\176\225\187\157i t\195\180i ta tao m\195\172nh m\
                 \\195\160y b\225\186\161n anh ch\225\187\139 em h\225\187\141 ch\195\186ng \
                 \\196\145\195\162y \196\145\195\179 kia \225\186\165y n\195\160y n\225\187\
                 \\141 \196\145\195\162u n\195\160o sao t\225\186\161i bao nhi\195\170u gi\
                 \\225\187\157 khi l\195\186c tr\198\176\225\187\155c sau tr\195\170n d\198\
                 \\176\225\187\155i trong ngo\195\160i gi\225\187\175a b\195\170n g\225\186\
                 \\167n xa c\195\185ng v\225\187\155i cho \196\145\225\186\191n t\225\187\
                 \\171 v\225\187\129 \225\187\159 qua theo b\225\186\177ng nh\198\176 \196\
                 \\145\225\187\131 kh\225\187\143i b\225\187\139 \196\145\198\176\225\187\
                 \\163c ph\225\186\163i c\225\186\167n mu\225\187\145n bi\225\186\191t th\
                 \\225\186\165y l\195\160m \196\145i n\195\179i h\225\187\143i"),
          ("zh", "\231\154\132 \228\186\134 \229\156\168 \230\152\175 \230\136\145 \230\156\
                 \\137 \229\146\140 \229\176\177 \228\184\141 \228\186\186 \233\131\189 \228\
                 \\184\128 \228\184\128\228\184\170 \228\184\138 \228\185\159 \229\190\136 \
                 \\229\136\176 \232\175\180 \232\166\129 \229\142\187 \228\189\160 \228\188\
                 \\154 \231\157\128 \230\178\161\230\156\137 \231\156\139 \229\165\189 \232\
                 \\135\170\229\183\177 \232\191\153 \233\130\163 \228\187\150 \229\165\185 \
                 \\229\174\131 \228\187\172 \230\136\145\228\187\172 \228\189\160\228\187\
                 \\172 \228\187\150\228\187\172 \232\191\153\228\184\170 \233\130\163\228\
                 \\184\170 \232\191\153\228\186\155 \233\130\163\228\186\155 \232\191\153\
                 \\233\135\140 \233\130\163\233\135\140 \229\147\170\233\135\140 \228\187\
                 \\128\228\185\136 \232\176\129")
        ]
        fun addEntry ((lang, packed), acc) =
          let
            val ws = splitSpaces packed
            val lowered = List.map lowerFold ws
            val set = StringSet.fromList lowered
          in
            StringMap.insert (acc, lang, (ws, set))
          end
      in
        List.foldl addEntry StringMap.empty raw
      end)

  fun normalizeLang (lang : string) : string =
    let
      val n = String.size lang
      fun findSep i =
        if i >= n then n
        else
          let val c = String.sub (lang, i)
          in if c = #"-" orelse c = #"_" then i else findSep (i + 1) end
      val prefix = Ascii.toLower (String.substring (lang, 0, findSep 0))
    in
      if prefix = "nb" orelse prefix = "nn" then "no" else prefix
    end

  fun stopwords (lang : string) : string list =
    let
      val key = normalizeLang lang
    in
      case StringMap.find (buildData (), key) of
        SOME (ws, _) => ws
      | NONE => []
    end

  fun isStopword (lang : string) (word : string) : bool =
    let
      val key = normalizeLang lang
    in
      case StringMap.find (buildData (), key) of
        SOME (_, set) => StringSet.member (set, lowerFold word)
      | NONE => false
    end
end
