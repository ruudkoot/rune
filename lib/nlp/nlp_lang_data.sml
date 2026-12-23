(* Multi-script and n-gram language identification profiles for 77 languages
   (docs/plans/lib/nlp.md, M8).
   Internal demand-loaded data module for `LangDetect`; not exported directly.

   Area: Machine learning, NLP, and vision *)
structure NlpLangData =
struct
  type raw_profile = {
    iso639_1 : string,
    iso639_3 : string,
    script : string,
    words : string,
    text : string,
    diagChars : string
  }

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cell = ref NONE
    in
      fn () =>
        case !cell of
          SOME v => v
        | NONE => let val v = build () in cell := SOME v; v end
    end

  val rawProfiles : unit -> raw_profile list =
    once (fn () => List.map (fn (a, b, c, w, t, d) =>
      {iso639_1 = a, iso639_3 = b, script = c, words = w, text = t, diagChars = d}) [
      ("en", "eng", "Latn",
       "the and of to a in is that it was for on are as with his they at be this have from or one had \
        \by word but not what all were we when your can said there use an each which she do how\
        \ their if will up other about out many then them these so some her would make like him\
        \ into time has look two more write go see number no way could people my than first wat\
        \er been call who oil its now find long down day did get come made may part going want \
        \know think work good new also back after only very just where most much well should be\
        \cause through between under while before every those both must could never always",
       "Natural language processing allows computers to understand written documents, analyze grammar,\
        \ and classify information accurately across different fields. People write books, arti\
        \cles, and messages every day using common words, prefixes, suffixes, and structured se\
        \ntences.",
       ""),
      ("es", "spa", "Latn",
       "de la que el en y a los del se las por un para con no una su al lo como m\195\161s pero sus le\
        \ ya o este s\195\173 porque esta entre cuando muy sin sobre tambi\195\169n me hasta ha\
        \y donde quien desde todo nos durante todos uno les ni contra otros ese eso ante ellos \
        \e esto m\195\173 antes algunos qu\195\169 unos yo otro otras otra \195\169l tanto esa \
        \estos mucho quienes nada muchos cual poco ella estar estas algunas algo nosotros mi mi\
        \s t\195\186 te ti tu tus ellas nosotras vosotros vosotras os m\195\173o m\195\173a sie\
        \mpre nunca ahora despu\195\169s",
       "El procesamiento del lenguaje natural permite analizar textos escritos en espa\195\177ol con a\
        \lta precisi\195\179n. Muchas personas utilizan herramientas digitales cada d\195\173a \
        \para comunicarse, aprender informaci\195\179n nueva, estudiar historia, leer libros im\
        \portantes y compartir conocimientos.",
       "\195\177\194\191\194\161"),
      ("fr", "fra", "Latn",
       "de la le et les des en un du une que est pour qui dans ce il pas plus par sur ne se au avec to\
        \ut faire son mettre autre on mais nous comme ou si leur y dire elle devoir avant deux \
        \m\195\170me prendre aussi celui donner bien o\195\185 fois vous encore nouveau aller c\
        \ela entre premier vouloir d\195\169j\195\160 grand mon me moins aucun lui temps tr\
        \\195\168s savoir falloir voir quelque sans raison notre dont non monde jour monsieur d\
        \emander tenir c'est qu'il l'on d'un d'une toujours jamais maintenant apr\195\168s",
       "Le traitement automatique des langues permet d'analyser des documents \195\169crits en fran\
        \\195\167ais avec beaucoup de pr\195\169cision. Aujourd'hui, plusieurs syst\195\168mes \
        \informatiques utilisent ces m\195\169thodes pour comprendre le sens des phrases, \
        \\195\169tudier la litt\195\169rature et traduire rapidement.",
       "\197\147\195\185\195\170\195\168\195\167\195\160\195\162\195\174\195\175\195\187"),
      ("de", "deu", "Latn",
       "der die und in den von zu das mit sich des auf f\195\188r ist im dem nicht ein eine als auch e\
        \s an werden aus er hat dass sie nach wird bei einer um am sind noch wie einem \195\188\
        \ber einen so zum war haben nur oder aber vor zur bis mehr durch man sein wurde sei pro\
        \ haben doch sehr hier alle wenn wieder dann unter mein weil kann muss immer schon jetz\
        \t zwischen ohne gegen w\195\164hrend",
       "Die Verarbeitung nat\195\188rlicher Sprache erm\195\182glicht es Computern, deutsche Texte zuv\
        \erl\195\164ssig zu verstehen und zu analysieren. Viele moderne Anwendungen nutzen stat\
        \istische Verfahren, um verschiedene W\195\182rter, S\195\164tze, Bedeutungen und wisse\
        \nschaftliche B\195\188cher genau zu erkennen.",
       "\195\159\195\164\195\182\195\188"),
      ("it", "ita", "Latn",
       "di e il la che in a per un una \195\168 non si sono da con su come ma pi\195\185 anche questo \
        \questa o al nel della dei delle nella tra fra io tu lui lei noi voi loro gli le mi ti \
        \ci vi ne mio tuo suo nostro vostro tutto tutti ogni molto poco tanto cos\195\172 gi\
        \\195\160 ancora mai sempre ora qui qua prima dopo senza contro essere avere fare poter\
        \e volere dovere abbiamo siamo hanno nostro vostro loro",
       "L'elaborazione del linguaggio naturale consente di analizzare testi scritti in italiano con gr\
        \ande precisione. Molte applicazioni moderne utilizzano modelli linguistici per compren\
        \dere correttamente le frasi, classificare i documenti e migliorare la ricerca quotidia\
        \na.",
       "\195\160\195\168\195\169\195\172\195\178\195\179\195\185"),
      ("pt", "por", "Latn",
       "de a o que e do da em um para \195\169 com n\195\163o uma os no se na por mais as dos como mas\
        \ foi ao ele das tem \195\160 seu sua ou ser quando muito h\195\161 nos j\195\161 est\
        \\195\161 eu tamb\195\169m s\195\179 pelo pela at\195\169 isso ela entre era depois sem\
        \ mesmo aos ter seus quem nas me esse eles est\195\163o voc\195\170 tinha foram essa nu\
        \m nem suas meu \195\160s minha t\195\170m numa pelos elas havia seja qual ser\195\161 \
        \n\195\179s tenho lhe deles essas esses pelas este fosse vamos sempre nunca agora",
       "O processamento de linguagem natural permite analisar textos escritos em portugu\195\170s com \
        \elevada precis\195\163o. Muitas aplica\195\167\195\181es modernas utilizam m\195\169to\
        \dos estat\195\173sticos para reconhecer palavras, compreender frases, estudar livros e\
        \ organizar informa\195\167\195\181es importantes.",
       "\195\163\195\181\195\167"),
      ("nl", "nld", "Latn",
       "de van een het en in is dat op te zijn voor met die niet aan er ook als maar om bij nog wel ui\
        \t over door naar dan zijn heeft kan worden of tot hij zij wij ze mijn hun wat wie waar\
        \ wanneer waarom hoe veel meer minder geen alle altijd nooit vaak soms nu hier daar wee\
        \r dus omdat hoewel terwijl zonder tegen tussen onder boven heel veel tijd jaar dag",
       "Natuurlijke taalverwerking maakt het mogelijk om Nederlandse teksten nauwkeurig te analyseren \
        \en te begrijpen. Veel moderne systemen gebruiken taalkundige kenmerken om woorden, zin\
        \nen, verhalen en documenten automatisch te herkennen en verwerken.",
       ""),
      ("sv", "swe", "Latn",
       "och i att det som en p\195\165 \195\164r av f\195\182r med till den har de inte om s\195\165 h\
        \an men var jag sig fr\195\165n vi du kan man n\195\164r \195\165r hon under eller d\
        \\195\164r nu ut vid efter upp skulle vara mot min mitt din ditt sin sitt v\195\165r v\
        \\195\165rt er ert deras mig dig honom henne oss dem denne denna detta dessa vilken vil\
        \ket vilka vad vem varf\195\182r hur alla allt varje ingen mycket mer ska alltid aldrig\
        \ redan sedan",
       "Naturlig spr\195\165kbehandling g\195\182r det m\195\182jligt att analysera svenska texter med\
        \ h\195\182g noggrannhet. M\195\165nga moderna datorsystem anv\195\164nder spr\195\165k\
        \liga m\195\182nster f\195\182r att k\195\164nna igen ord, f\195\182rst\195\165 meninga\
        \r, l\195\164sa b\195\182cker och bearbeta information snabbt och effektivt.",
       "\195\164\195\182\195\165"),
      ("da", "dan", "Latn",
       "og i at en et den det de der som p\195\165 med til af for ikke om men s\195\165 ved fra ud ind\
        \ op ned over under efter f\195\184r gennem mellem mod uden n\195\165r hvor hvordan hvo\
        \rfor hvem hvad jeg du han hun vi mig dig ham hende os jer dem min din sin vores deres \
        \denne dette disse alle hver ingen nogen mange mere meget kun ogs\195\165 nu her v\
        \\195\166re er var blive have har kunne kan ville skulle skal blev godt lide lige gode \
        \b\195\184ger sprog ret frihed altid aldrig",
       "Naturlig sprogbehandling g\195\184r det muligt at analysere danske tekster med stor pr\195\166\
        \cision. Mange moderne systemer bruger sproglige m\195\184nstre til at genkende ord, fo\
        \rst\195\165 s\195\166tninger, l\195\166se b\195\184ger og vurdere rettigheder, v\
        \\195\166rdighed, frihed og videnskab i samfundet.",
       "\195\166\195\184\195\165"),
      ("no", "nor", "Latn",
       "og i jeg det at en et den til er som p\195\165 de med han av ikke der s\195\165 var meg seg me\
        \n ett har om vi min mitt ha hadde hun n\195\165 over da ved fra du ut sin dem oss opp \
        \man kan hans hvor eller hva skal selv her alle vil bli noen noe skulle kunne dere n\
        \\195\165r v\195\166re kom annet andre denne dette disse hvilken hvilke hvem hvorfor hv\
        \ordan etter under mellom mot uten gjennom fordi hvis mens siden ble gj\195\184r mye li\
        \ke spr\195\165k b\195\184ker frihet rettigheter alltid aldri",
       "Naturlig spr\195\165kbehandling gj\195\184r det mulig \195\165 analysere norske tekster med h\
        \\195\184y n\195\184yaktighet. Mange moderne systemer bruker spr\195\165klige m\195\184\
        \nstre for \195\165 gjenkjenne ord, forst\195\165 setninger, lese b\195\184ker og behan\
        \dle dokumenter raskt n\195\165r vi g\195\165r p\195\165 tur ute i dag.",
       "\195\166\195\184\195\165"),
      ("fi", "fin", "Latn",
       "ja on ei ett\195\164 se joka olla h\195\164n ne kun my\195\182s niin kuin tai mutta t\195\164m\
        \\195\164 min\195\164 sin\195\164 me te he mit\195\164 kuka miss\195\164 mist\195\164 m\
        \ihin milloin miten miksi nyt aina jos koska vaikka viel\195\164 kaikki joku muu sama p\
        \aljon v\195\164h\195\164n hyvin ennen j\195\164lkeen yli alle ilman kanssa kohti v\
        \\195\164lill\195\164 kautta vastaava olemme olette ovat oli olisi voin voi pit\195\164\
        \\195\164 t\195\164ytyy huomenna menemme koko perheen",
       "Luonnollisen kielen k\195\164sittely mahdollistaa suomenkielisten tekstien tarkan analysoinnin\
        \ ja ymm\195\164rt\195\164misen. Monet nykyaikaiset j\195\164rjestelm\195\164t hy\
        \\195\182dynt\195\164v\195\164t kielimalleja tunnistaakseen sanoja, lauseita ja merkity\
        \ksi\195\164 tehokkaasti erilaisissa sovelluksissa.",
       "\195\164\195\182"),
      ("et", "est", "Latn",
       "ja on ei et see mis kes kui ka aga ning v\195\181i nii siis ma sa ta me te nad oma minu sinu t\
        \ema meie teie nende k\195\181ik iga m\195\181ni mitte pole ole olen oled olid oli olla\
        \ saama v\195\181ima pidama siin seal n\195\188\195\188d t\195\164na enne p\195\164rast\
        \ \195\188le all peal sees ees taga vahel l\195\164bi vastu koos v\195\164ga palju v\
        \\195\164he kus kuhu kust millal kuidas miks alati kunagi",
       "Loomuliku keele t\195\182\195\182tlus v\195\181imaldab eestikeelseid tekste t\195\164pselt ana\
        \l\195\188\195\188sida ja m\195\181ista. Paljud t\195\164nap\195\164evased s\195\188ste\
        \emid kasutavad statistilisi mudeleid s\195\181nade, lausete, raamatute ja dokumentide \
        \automaatseks tuvastamiseks ning t\195\182\195\182tlemiseks.",
       "\195\181\195\164\195\182\195\188"),
      ("pl", "pol", "Latn",
       "i w na z do o a \197\188e si\196\153 nie to jest s\196\133 by\196\135 by\197\130 by\197\130a b\
        \y\197\130o byli b\196\153d\196\153 b\196\153dzie mie\196\135 mam ma maj\196\133 mia\
        \\197\130 od po za przez przy dla przed nad pod mi\196\153dzy bez wok\195\179\197\130 p\
        \odczas wed\197\130ug mimo dzi\196\153ki przeciwko jako jak gdy kiedy je\197\155li poni\
        \ewa\197\188 bo aby \197\188eby lecz ale jednak wi\196\153c zatem dlatego albo lub czy \
        \ani te\197\188 r\195\179wnie\197\188 oraz jeszcze ju\197\188 teraz wtedy tutaj tam zaw\
        \sze nigdy cz\196\153sto bardzo ma\197\130o du\197\188o",
       "Przetwarzanie j\196\153zyka naturalnego pozwala dok\197\130adnie analizowa\196\135 teksty napi\
        \sane w j\196\153zyku polskim. Wiele wsp\195\179\197\130czesnych system\195\179w inform\
        \atycznych wykorzystuje modele statystyczne do rozpoznawania s\197\130\195\179w, zda\
        \\197\132 oraz znaczenia dokument\195\179w i ksi\196\133\197\188ek.",
       "\197\130\196\133\196\135\196\153\197\132\197\155\197\186\197\188"),
      ("cs", "ces", "Latn",
       "a v na se je to z \197\190e s do o i pro za po k jako ale tak si od u\197\190 tak\195\169 by n\
        \ebo kdy\197\190 co kter\195\189 kter\195\161 kter\195\169 kde kam kdy pro\196\141 j\
        \\195\161 ty on ona ono my vy oni jsem jsi jsme jste jsou byl bude m\195\173t m\195\161\
        \m nem\195\161 ne ano velmi v\195\173ce jen je\197\161t\196\155 st\195\161le proto prot\
        \o\197\190e aby ne\197\190 jak kdo tento ten ta tyto v\197\190dy nikdy dnes z\195\173tr\
        \a",
       "Zpracov\195\161n\195\173 p\197\153irozen\195\169ho jazyka umo\197\190\197\136uje po\196\141\
        \\195\173ta\196\141\197\175m spolehliv\196\155 analyzovat \196\141esk\195\169 texty a d\
        \okumenty. Mnoho modern\195\173ch syst\195\169m\197\175 vyu\197\190\195\173v\195\161 st\
        \atistick\195\169 modely pro p\197\153esn\195\169 rozpozn\195\161v\195\161n\195\173 slo\
        \v, v\196\155t, knih a jazykov\195\189ch souvislost\195\173.",
       "\197\153\196\155\197\175\196\141\197\161\197\190\195\189\195\161\195\173\195\169\195\186\
        \\196\143\197\165\197\136"),
      ("sk", "slk", "Latn",
       "a v na sa je to z \197\190e s do o i pre za po k ako ale tak si od u\197\190 tie\197\190 by al\
        \ebo ke\196\143 \196\141o ktor\195\189 ktor\195\161 ktor\195\169 kde kam kedy pre\
        \\196\141o ja ty on ona ono my vy oni som si sme ste s\195\186 bol bude ma\197\165 m\
        \\195\161m nem\195\161 nie \195\161no ve\196\190mi viac len e\197\161te st\195\161le pr\
        \eto preto\197\190e aby ne\197\190 kto tento ten t\195\161 tieto \196\190udia m\195\180\
        \c\197\165 musie\197\165 v\197\190dy nikdy dnes zajtra",
       "Spracovanie prirodzen\195\169ho jazyka umo\197\190\197\136uje po\196\141\195\173ta\196\141om s\
        \po\196\190ahlivo analyzova\197\165 slovensk\195\169 texty a dokumenty. Mnoho modern\
        \\195\189ch syst\195\169mov vyu\197\190\195\173va \197\161tatistick\195\169 modely na p\
        \resn\195\169 rozpozn\195\161vanie slov, viet, kn\195\173h a jazykov\195\189ch s\
        \\195\186vislost\195\173.",
       "\195\180\196\190\196\186\197\149\195\164\196\141\197\161\197\190\195\189\195\161\195\173\
        \\195\169\195\186\196\143\197\165\197\136"),
      ("hr", "hrv", "Latn",
       "i u na da je se za od s do o su kao \197\161to ali po iz te ili sam si smo ste bio bila bilo b\
        \ili \196\135e biti ima nema mo\197\190e treba tko gdje kada kako za\197\161to ovaj ova\
        \ ovo taj ta to sve svaki neki mnogo malo vrlo vi\197\161e manje uvijek nikada sada ovd\
        \je tamo jer ako dok nego ve\196\135 jo\197\161 samo tako tako\196\145er me\196\145utim\
        \ hrvatski jezik vrijeme svijet tisu\196\135a op\196\135ina kruh vlak \196\135emo",
       "Obrada prirodnog jezika omogu\196\135uje ra\196\141unalima pouzdano analiziranje hrvatskih tek\
        \stova i dokumenata. Mnogi suvremeni sustavi koriste statisti\196\141ke modele za to\
        \\196\141no prepoznavanje rije\196\141i, re\196\141enica i jezi\196\141nih zna\196\141e\
        \nja u znanosti, kulturi i dru\197\161tvu.",
       "\196\141\196\135\196\145\197\161\197\190"),
      ("sl", "slv", "Latn",
       "in v na da je se za od s do o so kot kaj ali po iz ter sem si smo ste bil bila bilo bili bo bi\
        \ti ima nima lahko mora kdo kje kdaj kako zakaj ta to te ti vse vsak nekateri veliko ma\
        \lo zelo ve\196\141 manj vedno nikoli zdaj tukaj tam ker \196\141e medtem ko vendar \
        \\197\190e \197\161e samo tako tudi v\196\141asih slovenija slovenski jezik ljudje \
        \\196\141as delo svet vsako jutro grem pe\197\161",
       "Obdelava naravnega jezika omogo\196\141a ra\196\141unalnikom zanesljivo analizo slovenskih bes\
        \edil in dokumentov. \197\160tevilni sodobni sistemi uporabljajo statisti\196\141ne mod\
        \ele za natan\196\141no prepoznavanje besed, stavkov in pomenov v razli\196\141nih knji\
        \gah.",
       "\196\141\197\161\197\190"),
      ("sr", "srp", "Latn",
       "i u na da je se za od sa do o su kao \197\161to ali po iz te ili sam si smo ste bio bila bilo \
        \bili \196\135e biti ima nema mo\197\190e treba ko gde kada kako za\197\161to ovaj ova \
        \ovo taj ta to sve svaki neki mnogo malo veoma vi\197\161e manje uvek nikada sada ovde \
        \tamo jer ako dok nego ve\196\135 jo\197\161 samo tako tako\196\145e me\196\145utim srp\
        \ski jezik vreme svet hiljada op\197\161tina hleb voz \196\135emo pored reke",
       "Obrada prirodnog jezika omogu\196\135ava ra\196\141unarima pouzdano analiziranje srpskih tekst\
        \ova i dokumenata. Mnogi savremeni sistemi koriste statisti\196\141ke modele za ta\
        \\196\141no prepoznavanje re\196\141i, re\196\141enica i jezi\196\141kih zna\196\141enj\
        \a u nauci, kulturi i dru\197\161tvu.",
       "\196\141\196\135\196\145\197\161\197\190"),
      ("sr", "srp", "Cyrl",
       "\208\184 \209\131 \208\189\208\176 \208\180\208\176 \209\152\208\181 \209\129\208\181 \208\183\
        \\208\176 \208\190\208\180 \209\129\208\176 \208\180\208\190 \208\190 \209\129\209\131 \
        \\208\186\208\176\208\190 \209\136\209\130\208\190 \208\176\208\187\208\184 \208\191\
        \\208\190 \208\184\208\183 \209\130\208\181 \208\184\208\187\208\184 \209\129\208\176\
        \\208\188 \209\129\208\184 \209\129\208\188\208\190 \209\129\209\130\208\181 \208\177\
        \\208\184\208\190 \208\177\208\184\208\187\208\176 \208\177\208\184\208\187\208\190 \
        \\208\177\208\184\208\187\208\184 \209\155\208\181 \208\177\208\184\209\130\208\184 \
        \\208\184\208\188\208\176 \208\189\208\181\208\188\208\176 \208\188\208\190\208\182\
        \\208\181 \209\130\209\128\208\181\208\177\208\176 \208\186\208\190 \208\179\208\180\
        \\208\181 \208\186\208\176\208\180\208\176 \208\186\208\176\208\186\208\190 \208\183\
        \\208\176\209\136\209\130\208\190 \208\190\208\178\208\176\209\152 \208\190\208\178\
        \\208\176 \208\190\208\178\208\190 \209\130\208\176\209\152 \209\130\208\176 \209\130\
        \\208\190 \209\129\208\178\208\181 \209\129\208\178\208\176\208\186\208\184 \208\189\
        \\208\181\208\186\208\184 \208\188\208\189\208\190\208\179\208\190 \208\188\208\176\
        \\208\187\208\190 \208\178\208\181\208\190\208\188\208\176 \208\178\208\184\209\136\
        \\208\181 \208\188\208\176\209\154\208\181 \209\131\208\178\208\181\208\186 \208\189\
        \\208\184\208\186\208\176\208\180\208\176 \209\129\208\176\208\180\208\176 \208\190\
        \\208\178\208\180\208\181 \209\130\208\176\208\188\208\190 \209\152\208\181\209\128 \
        \\208\176\208\186\208\190 \208\180\208\190\208\186 \208\189\208\181\208\179\208\190 \
        \\208\178\208\181\209\155 \209\152\208\190\209\136 \209\129\208\176\208\188\208\190 \
        \\209\130\208\176\208\186\208\190 \209\130\208\176\208\186\208\190\209\146\208\181 \
        \\208\188\208\181\209\146\209\131\209\130\208\184\208\188 \209\129\209\128\208\191\
        \\209\129\208\186\208\184 \209\152\208\181\208\183\208\184\208\186 \208\178\209\128\
        \\208\181\208\188\208\181 \209\129\208\178\208\181\209\130 \209\133\208\184\209\153\
        \\208\176\208\180\208\176 \208\190\208\191\209\136\209\130\208\184\208\189\208\176 \
        \\209\133\208\187\208\181\208\177 \208\178\208\190\208\183 \209\155\208\181\208\188\
        \\208\190 \208\191\208\190\209\128\208\181\208\180 \209\128\208\181\208\186\208\181",
       "\208\158\208\177\209\128\208\176\208\180\208\176 \208\191\209\128\208\184\209\128\208\190\
        \\208\180\208\189\208\190\208\179 \209\152\208\181\208\183\208\184\208\186\208\176 \
        \\208\190\208\188\208\190\208\179\209\131\209\155\208\176\208\178\208\176 \209\128\
        \\208\176\209\135\209\131\208\189\208\176\209\128\208\184\208\188\208\176 \208\191\
        \\208\190\209\131\208\183\208\180\208\176\208\189\208\190 \208\176\208\189\208\176\
        \\208\187\208\184\208\183\208\184\209\128\208\176\209\154\208\181 \209\129\209\128\
        \\208\191\209\129\208\186\208\184\209\133 \209\130\208\181\208\186\209\129\209\130\
        \\208\190\208\178\208\176 \208\184 \208\180\208\190\208\186\209\131\208\188\208\181\
        \\208\189\208\176\209\130\208\176. \208\156\208\189\208\190\208\179\208\184 \209\129\
        \\208\176\208\178\209\128\208\181\208\188\208\181\208\189\208\184 \209\129\208\184\
        \\209\129\209\130\208\181\208\188\208\184 \208\186\208\190\209\128\208\184\209\129\
        \\209\130\208\181 \209\129\209\130\208\176\209\130\208\184\209\129\209\130\208\184\
        \\209\135\208\186\208\181 \208\188\208\190\208\180\208\181\208\187\208\181 \208\183\
        \\208\176 \209\130\208\176\209\135\208\189\208\190 \208\191\209\128\208\181\208\191\
        \\208\190\208\183\208\189\208\176\208\178\208\176\209\154\208\181 \209\128\208\181\
        \\209\135\208\184, \209\128\208\181\209\135\208\181\208\189\208\184\209\134\208\176 \
        \\208\184 \209\152\208\181\208\183\208\184\209\135\208\186\208\184\209\133 \208\183\
        \\208\189\208\176\209\135\208\181\209\154\208\176 \209\131 \208\189\208\176\209\131\
        \\209\134\208\184, \208\186\209\131\208\187\209\130\209\131\209\128\208\184 \208\184 \
        \\208\180\209\128\209\131\209\136\209\130\208\178\209\131.",
       "\209\155\209\146\209\152\209\153\209\154\209\159"),
      ("bs", "bos", "Latn",
       "i u na da je se za od sa do o su kao \197\161to ali po iz te ili sam si smo ste bio bila bilo \
        \bili \196\135e biti ima nema mo\197\190e treba ko \197\161ta gdje kada kako za\197\161\
        \to ovaj ova ovo taj ta to sve svaki neki mnogo malo veoma vi\197\161e manje uvijek nik\
        \ada sada ovdje tamo jer ako dok nego ve\196\135 jo\197\161 samo tako tako\196\145er me\
        \\196\145utim bosanski jezik vrijeme svijet hiljada op\196\135ina historija ljudi knjig\
        \a dan",
       "Obrada prirodnog jezika omogu\196\135ava ra\196\141unarima pouzdano analiziranje bosanskih tek\
        \stova i dokumenata. Mnogi savremeni sistemi koriste statisti\196\141ke modele za ta\
        \\196\141no prepoznavanje rije\196\141i, re\196\141enica i jezi\196\141kih zna\196\141e\
        \nja u nauci, kulturi i dru\197\161tvu.",
       "\196\141\196\135\196\145\197\161\197\190"),
      ("ro", "ron", "Latn",
       "\200\153i \195\174n de la cu pe un o a se ca nu s\196\131 din pentru c\196\131 mai sunt este e\
        \ra fost fi au are am avea face poate trebuie care cine ce unde c\195\162nd cum dac\
        \\196\131 de\200\153i deoarece \195\174ns\196\131 dar sau ori nici deci acest aceast\
        \\196\131 ace\200\153ti aceste tot toat\196\131 to\200\155i foarte mult pu\200\155in de\
        \ja \195\174nc\196\131 mereu niciodat\196\131 acum aici acolo \195\174nainte dup\
        \\196\131 peste sub \195\174ntre f\196\131r\196\131 c\196\131tre despre asupra",
       "Prelucrarea limbajului natural permite calculatoarelor s\196\131 analizeze cu precizie texte s\
        \crise \195\174n limba rom\195\162n\196\131. Multe sisteme moderne utilizeaz\196\131 me\
        \tode statistice pentru a recunoa\200\153te cuvinte, propozi\200\155ii \200\153i docume\
        \nte \195\174ntr-un mod eficient \200\153i rapid.",
       "\196\131\195\162\195\174\200\153\200\155\197\159\197\163"),
      ("hu", "hun", "Latn",
       "a az \195\169s vagy de hanem mert hogy ha mint mikor ahol mi\195\169rt hogyan ki mi aki amely \
        \ami \195\169n te \197\145 ti \197\145k nekem neked neki nek\195\188nk nekik ez ezek az\
        \ok itt ott most m\195\161r m\195\169g mindig soha nagyon kev\195\169s sok t\195\182bb \
        \minden semmi m\195\161s saj\195\161t van vagyok vagyunk vannak volt lesz nincs nem ne \
        \igen be fel le \195\161t el meg alatt felett el\197\145tt mellett k\195\182z\195\182tt\
        \ n\195\169lk\195\188l",
       "A term\195\169szetes nyelvfeldolgoz\195\161s lehet\197\145v\195\169 teszi a sz\195\161m\
        \\195\173t\195\179g\195\169pek sz\195\161m\195\161ra a magyar sz\195\182vegek pontos el\
        \emz\195\169s\195\169t \195\169s meg\195\169rt\195\169s\195\169t. Sz\195\161mos modern \
        \rendszer haszn\195\161l statisztikai modelleket a szavak, mondatok, k\195\182nyvek \
        \\195\169s dokumentumok felismer\195\169s\195\169re Budapesten.",
       "\197\145\197\177\195\161\195\169\195\173\195\179\195\182\195\186\195\188"),
      ("tr", "tur", "Latn",
       "ve bir bu da de ile i\195\167in ne o ki mi m\196\177 mu m\195\188 ama fakat ancak \195\167\
        \\195\188nk\195\188 e\196\159er ise veya ya \195\167ok daha en gibi kadar g\195\182re \
        \\195\188zere kar\197\159\196\177 ra\196\159men hakk\196\177nda i\195\167inde alt\
        \\196\177nda \195\188st\195\188nde sonra \195\182nce \197\159imdi hala art\196\177k baz\
        \en asla hi\195\167 evet hay\196\177r de\196\159il var yok ben sen biz siz onlar benim \
        \senin onun bizim sizin bana sana ona",
       "Do\196\159al dil i\197\159leme, bilgisayarlar\196\177n T\195\188rk\195\167e metinleri do\
        \\196\159ru bir \197\159ekilde analiz etmesini ve anlamas\196\177n\196\177 sa\196\159la\
        \r. G\195\188n\195\188m\195\188zde bir\195\167ok sistem kelimeleri, c\195\188mleleri ve\
        \ belgeleri tan\196\177mak i\195\167in istatistiksel y\195\182ntemler kullanmaktad\
        \\196\177r.",
       "\196\159\197\159\196\177\195\167\195\182\195\188"),
      ("az", "aze", "Latn",
       "v\201\153 bir bu da d\201\153 il\201\153 \195\188\195\167\195\188n n\201\153 o ki m\196\177 mi\
        \ mu m\195\188 amma lakin \195\167\195\188nki \201\153g\201\153r is\201\153 v\201\153 y\
        \a \195\167ox daha \201\153n kimi q\201\153d\201\153r g\195\182r\201\153 \195\188zr\
        \\201\153 qar\197\159\196\177 haqq\196\177nda i\195\167ind\201\153 alt\196\177nda \
        \\195\188st\195\188nd\201\153 sonra \201\153vv\201\153l indi h\201\153l\201\153 art\
        \\196\177q b\201\153z\201\153n he\195\167 b\201\153li xeyr deyil var yox m\201\153n s\
        \\201\153n biz siz onlar m\201\153nim s\201\153nin onun bizim sizin m\201\153n\201\153 \
        \s\201\153n\201\153 ona az\201\153rbaycan",
       "T\201\153bii dil emal\196\177 komp\195\188terl\201\153rin Az\201\153rbaycan dilind\201\153 yaz\
        \\196\177lm\196\177\197\159 m\201\153tnl\201\153ri d\201\153qiq t\201\153hlil etm\
        \\201\153sin\201\153 v\201\153 anlamas\196\177na imkan verir. M\195\188asir sisteml\
        \\201\153r s\195\182zl\201\153ri, c\195\188ml\201\153l\201\153ri v\201\153 s\201\153n\
        \\201\153dl\201\153ri avtomatik m\195\188\201\153yy\201\153n etm\201\153k \195\188\
        \\195\167\195\188n statistik \195\188sullardan istifad\201\153 edir.",
       "\201\153\196\159\197\159\196\177\195\167\195\182\195\188"),
      ("uz", "uzb", "Latn",
       "va bir bu ham bilan uchun ki da ga dan ning esa lekin ammo chunki agar yoki deb ekan edi bor y\
        \o'q kerak mumkin men sen u biz siz ular o'z har ikki uch ko'p oz juda yaxshi yangi kat\
        \ta kichik nima kim qayerda qanday qachon nega bo'lib bo'ladi bo'ldi o'zbek tili shahar\
        \ odam kitob vaqt kun yil ertaga ertalab do'stlarim",
       "Tabiiy tilni qayta ishlash kompyuterlarga o'zbek tilidagi matnlarni aniq tahlil qilish va tush\
        \unish imkonini beradi. Zamonaviy tizimlar so'zlarni, gaplarni va hujjatlarni avtomatik\
        \ aniqlash uchun statistik usullardan keng foydalanadi.",
       ""),
      ("id", "ind", "Latn",
       "yang dan di ke dari untuk dengan pada ini itu adalah tidak dalam akan juga atau bisa sudah tel\
        \ah karena tetapi namun bahwa saya anda mereka kami kita lebih sangat harus dapat oleh \
        \seperti sebagai saat ketika jika apabila tersebut masih belum hanya semua banyak orang\
        \ bagaimana mengapa siapa apa mana berapa pemerintah negara rumah kantor uang besok ing\
        \in membeli mempunyai merdeka martabat hak dilahirkan sama selalu sering sekarang teman\
        \ mobil berangkat mengambil berjalan",
       "Pemrosesan bahasa alami memungkinkan komputer menganalisis teks berbahasa Indonesia secara aku\
        \rat dan cepat. Banyak sistem modern menggunakan metode statistik untuk mengenali kata,\
        \ memahami kalimat, dan mengelompokkan dokumen penting karena bisa membantu masyarakat \
        \membeli barang dan berangkat bekerja setiap hari.",
       ""),
      ("ms", "msa", "Latn",
       "yang dan di ke dari untuk dengan pada ini itu adalah ialah iaitu tidak bukan dalam akan juga a\
        \tau boleh sudah telah kerana tetapi namun bahawa saya awak anda mereka kami kita lebih\
        \ amat sangat mesti perlu dapat oleh seperti sebagai ketika apabila jika sekiranya ters\
        \ebut masih belum hanya sahaja semua ramai banyak orang bagaimana mengapa siapa apa man\
        \a berapa kerajaan negeri wang rumah kereta pejabat hendak mahu esok selalu bebas samar\
        \ata kemuliaan kini kawan bas",
       "Pemprosesan bahasa semula jadi membolehkan komputer menganalisis teks berbahasa Melayu dengan \
        \tepat dan pantas. Banyak sistem moden menggunakan kaedah statistik bagi mengenali perk\
        \ataan, memahami ayat serta menyusun maklumat penting kerana boleh membantu kerajaan da\
        \n rakyat setiap hari.",
       ""),
      ("tl", "tgl", "Latn",
       "ang ng sa na at ay mga ko mo niya namin natin nila ako ikaw siya kami tayo kayo sila ito iyan \
        \iyon dito doon para dahil kung kapag habang hindi oo wala may mayroon po ba naman lang\
        \ lamang din rin pa saan kailan paano ano sino bakit maganda mabuti salamat araw gabi t\
        \ao bahay",
       "Ang pagproseso ng natural na wika ay nagbibigay daan sa mga kompyuter na suriin ang mga teksto\
        \ng nakasulat sa wikang Tagalog nang may mataas na katumpakan. Maraming makabagong sist\
        \ema ang gumagamit ng mga pamamaraang istatistika upang maunawaan ang mga pangungusap.",
       ""),
      ("vi", "vie", "Latn",
       "v\195\160 c\225\187\167a l\195\160 c\195\179 trong \196\145\198\176\225\187\163c cho v\
        \\225\187\155i kh\195\180ng m\225\187\153t nh\225\187\175ng c\195\161c n\195\160y \
        \\196\145\195\163 \196\145ang s\225\186\189 v\225\187\129 \196\145\225\187\131 khi t\
        \\225\187\171 nh\198\176 nh\198\176ng n\225\186\191u v\195\172 n\195\170n r\225\186\165\
        \t nhi\225\187\129u h\198\161n nh\225\186\165t m\225\187\141i m\225\187\151i t\
        \\225\186\165t c\225\186\163 ng\198\176\225\187\157i t\195\180i b\225\186\161n ch\
        \\195\186ng t\195\180i h\225\187\141 \196\145\195\162y \196\145\195\179 kia n\195\160o \
        \sao t\225\186\161i bao nhi\195\170u tr\195\170n d\198\176\225\187\155i ngo\195\160i gi\
        \\225\187\175a b\195\170n g\225\186\167n xa c\195\185ng theo b\225\186\177ng qua l\
        \\225\186\161i \196\145i n\195\179i l\195\160m bi\225\186\191t th\225\186\165y mu\
        \\225\187\145n c\225\186\167n ph\225\186\163i",
       "X\225\187\173 l\195\189 ng\195\180n ng\225\187\175 t\225\187\177 nhi\195\170n cho ph\195\169p \
        \m\195\161y t\195\173nh ph\195\162n t\195\173ch c\195\161c v\196\131n b\225\186\163n ti\
        \\225\186\191ng Vi\225\187\135t m\225\187\153t c\195\161ch ch\195\173nh x\195\161c v\
        \\195\160 hi\225\187\135u qu\225\186\163. Nhi\225\187\129u h\225\187\135 th\225\187\145\
        \ng hi\225\187\135n \196\145\225\186\161i s\225\187\173 d\225\187\165ng m\195\180 h\
        \\195\172nh th\225\187\145ng k\195\170 \196\145\225\187\131 nh\225\186\173n di\
        \\225\187\135n t\225\187\171 ng\225\187\175, hi\225\187\131u c\195\162u v\196\131n v\
        \\195\160 ph\195\162n lo\225\186\161i t\195\160i li\225\187\135u.",
       "\196\145\198\161\198\176\196\131\195\162\195\170\195\180\195\160\225\186\163\195\163\195\161\
        \\225\186\161\225\186\177\225\186\175\225\186\179\225\186\181\225\186\183\225\186\167\
        \\225\186\165\225\186\169\225\186\171\225\186\173\195\168\225\186\187\225\186\189\
        \\195\169\225\186\185\225\187\129\225\186\191\225\187\131\225\187\133\225\187\135\
        \\195\172\225\187\137\196\169\195\173\225\187\139\195\178\225\187\143\195\181\195\179\
        \\225\187\141\225\187\147\225\187\145\225\187\149\225\187\151\225\187\153\225\187\157\
        \\225\187\155\225\187\159\225\187\161\225\187\163\195\185\225\187\167\197\169\195\186\
        \\225\187\165\225\187\171\225\187\169\225\187\173\225\187\175\225\187\177\225\187\179\
        \\225\187\183\225\187\185\195\189\225\187\181"),
      ("sw", "swa", "Latn",
       "na ya wa kwa ni katika la za cha vya pa ku mu mimi wewe yeye sisi ninyi wao hii hiyo ile hizi \
        \wale lakini au kama kwamba hivyo pia sana watu habari nzuri asante karibu ndiyo hapana\
        \ bila baada kabla juu chini mbele nyuma moja mbili tatu nne tano nani nini wapi lini v\
        \ipi kwa nini siku leo",
       "Usindikaji wa lugha asilia unawezesha kompyuta kuchambua maandishi ya Kiswahili kwa usahihi mk\
        \ubwa. Mifumo mingi ya kisasa hutumia mbinu za takwimu kutambua maneno, kuelewa sentens\
        \i na kupanga taarifa muhimu kwa ajili ya mawasiliano.",
       ""),
      ("af", "afr", "Latn",
       "die van 'n en in is dat op te wees vir met nie aan ook as maar om by nog wel uit deur na dan h\
        \et kan word of tot ek jy hy sy ons julle hulle my jou haar se wat wie waar wanneer hoe\
        \kom hoe baie meer minder geen alle altyd nooit dikwels soms nou hier daar dus omdat al\
        \hoewel terwyl sonder teen tussen onder bo sal moet wil",
       "Natuurlike taalverwerking maak dit moontlik om Afrikaanse tekste akkuraat te ontleed en te ver\
        \staan. Baie moderne stelsels gebruik taalkundige patrone om woorde, sinne en dokumente\
        \ outomaties te herken en te klassifiseer vir daaglikse gebruik.",
       "\195\170\195\171\195\174\195\175\195\180\195\187"),
      ("ca", "cat", "Latn",
       "de la el i en a que per un una els les amb del dels al als es no com m\195\169s per aix\
        \\195\178 per\195\178 o si quan molt poc tot tota tots algun cap cada altres meu teu se\
        \u nostre vostre jo tu ell ella nosaltres vosaltres ells \195\169s s\195\179n era ser e\
        \star va he ha hem han tenir fer poder s\195\173 tamb\195\169 ja mai sempre ara aqu\
        \\195\173 all\195\160 abans despr\195\169s sense sobre sota entre",
       "El processament del llenguatge natural permet analitzar textos escrits en catal\195\160 amb un\
        \a precisi\195\179 elevada. Moltes aplicacions modernes utilitzen m\195\168todes estad\
        \\195\173stics per recon\195\168ixer paraules, entendre frases i organitzar informaci\
        \\195\179 de manera paral\194\183lela i eficient.",
       "\194\183\195\167\195\168\195\178\195\160\195\169\195\173\195\179\195\186\195\188"),
      ("gl", "glg", "Latn",
       "de a o que e do da en un unha para \195\169 con non os as dos das no na nos nas ao \195\161 po\
        \r mais tam\195\169n moi como pero ou se cando onde quen todo toda todos alg\195\186n a\
        \lgo ning\195\186n ningu\195\169n nada outro mesmo moito pouco tanto sempre nunca agora\
        \ antes despois aqu\195\173 al\195\173 ser son era foi estar est\195\161 est\195\161n t\
        \er ten te\195\177en facer pode sen sobre baixo entre durante contra polo pola noso nos\
        \a teu meu seu imos",
       "O procesamento da linguaxe natural permite analizar textos escritos en galego con gran precisi\
        \\195\179n. Moitas aplicaci\195\179ns modernas utilizan m\195\169todos estat\195\173sti\
        \cos para reco\195\177ecer palabras, comprender frases, ler libros e organizar informac\
        \i\195\179n importante polo cami\195\177o.",
       "\195\177\195\161\195\169\195\173\195\179\195\186\195\188"),
      ("eu", "eus", "Latn",
       "eta da dira zen ziren ez bai ere bat du dute zuen zuten izan egin hori hau haiek oso asko bain\
        \a edo nahi behar guztiak nola non noiz zer nor zergatik ni zu gu zuek nire zure gure b\
        \ere haien bi hiru lau bost egun urte gizon emakume etxe herri hiri liburu hitz esan jo\
        \an etorri ikusi jakin",
       "Hizkuntza naturalaren prozesamenduak ordenagailuei euskarazko testuak zehaztasunez aztertzeko \
        \eta ulertzeko aukera ematen die. Gaur egungo sistema askok metodo estatistikoak erabil\
        \tzen dituzte hitzak, esaldiak eta dokumentuak automatikoki bereizteko.",
       ""),
      ("cy", "cym", "Latn",
       "y yr yn ar o i a ac mae roedd bydd bod wedi wrth gan am dan heb gyda ni chi nhw fi ti ef hi ei\
        \ eu ein eich dyma hon hwn hyn pwy beth ble pryd sut pam ond os pan fel llawer mawr bac\
        \h da un dau tri pedwar pump dydd blwyddyn dyn gwlad tref llyfr gair dweud mynd dod gwe\
        \ld gwybod",
       "Mae prosesu iaith naturiol yn galluogi cyfrifiaduron i ddadansoddi a deall testunau Cymraeg yn\
        \ gywir. Mae llawer o systemau modern yn defnyddio dulliau ystadegol i adnabod geiriau,\
        \ brawddegau a dogfennau yn effeithiol bob dydd.",
       "\197\181\197\183\195\162\195\170\195\174\195\180\195\187"),
      ("ga", "gle", "Latn",
       "an na ar ag le i sa san den don \195\179n is t\195\161 bh\195\173 beidh n\195\173 nach go gur \
        \m\195\161 ach agus n\195\179 mar m\195\169 t\195\186 s\195\169 s\195\173 muid sibh sia\
        \d seo sin si\195\186d cad c\195\169 c\195\161 cathain conas f\195\161th maith m\
        \\195\179r beag aon d\195\179 tr\195\173 ceathair c\195\186ig l\195\161 bliain duine t\
        \\195\173r baile leabhar focal r\195\161 dul teacht feice\195\161il fios",
       "Cuireann pr\195\179ise\195\161il teanga n\195\161d\195\186rtha ar chumas r\195\173omhair\
        \\195\173 t\195\169acsanna Gaeilge a anail\195\173si\195\186 agus a thuiscint go cruinn\
        \. \195\154s\195\161ideann go leor c\195\179ras nua-aimseartha modhanna staidrimh chun \
        \focail, abairt\195\173 agus doicim\195\169id a aithint go h\195\169ifeachtach.",
       "\195\161\195\169\195\173\195\179\195\186"),
      ("is", "isl", "Latn",
       "og \195\173 a\195\176 er sem \195\161 vi\195\176 um til en ekki fyrir me\195\176 af var voru e\
        \ru vera hafa hefur geta skal mun \195\169g \195\190\195\186 hann h\195\186n \195\190a\
        \\195\176 vi\195\176 \195\190i\195\176 \195\190eir \195\190\195\166r \195\190au \
        \\195\190essi \195\190etta s\195\161 s\195\186 hver hva\195\176 hvar hven\195\166r hver\
        \nig hvers vegna mj\195\182g miki\195\176 l\195\173ti\195\176 gott n\195\189tt st\
        \\195\179r l\195\173til allir allt enginn einhver l\195\173ka n\195\186 h\195\169r \
        \\195\190ar \195\161\195\176ur eftir \195\161n undir yfir milli dag",
       "M\195\161lt\195\166kni gerir t\195\182lvum kleift a\195\176 greina og skilja \195\173slenska t\
        \exta af mikilli n\195\161kv\195\166mni. M\195\182rg n\195\186t\195\173makerfi nota t\
        \\195\182lfr\195\166\195\176ilegar a\195\176fer\195\176ir til a\195\176 \195\190ekkja o\
        \r\195\176, setningar og skj\195\182l \195\161 sj\195\161lfvirkan h\195\161tt fyrir all\
        \a notendur.",
       "\195\190\195\176\195\166\195\182\195\161\195\169\195\173\195\179\195\186\195\189"),
      ("lt", "lit", "Latn",
       "ir \196\175 kad su i\197\161 tai yra buvo bus b\197\171ti turi gali reikia a\197\161 tu jis ji\
        \ mes j\197\171s jie jos mano tavo jo jos m\197\171s\197\179 j\197\171s\197\179 j\
        \\197\179 \197\161is \197\161i \197\161ie \197\161ios tas ta tie tos labai daug ma\
        \\197\190ai gerai naujas didelis ma\197\190as visi viskas kas kur kada kaip kod\196\151\
        \l bet arba nes jei nors dar jau tik taip ne \196\141ia ten dabar tada po prie\197\161 \
        \per be tarp d\196\151l pagal",
       "Nat\197\171ralios kalbos apdorojimas leid\197\190ia kompiuteriams tiksliai analizuoti ir supra\
        \sti lietuvi\197\161kus tekstus. Daugelis \197\161iuolaikini\197\179 sistem\197\179 nau\
        \doja statistinius metodus \197\190od\197\190iams, sakiniams ir dokumentams automati\
        \\197\161kai atpa\197\190inti bei tvarkyti.",
       "\196\151\196\175\197\179\197\171\196\133\196\141\197\161\197\190\196\153"),
      ("lv", "lav", "Latn",
       "un ir ar par uz no pa pie bez p\196\147c pirms zem virs starp l\196\171dz caur d\196\147\
        \\196\188 ka kas kur kad k\196\129 k\196\129p\196\147c bet vai jo ja lai gan v\196\147l\
        \ jau tikai t\196\129 n\196\147 es tu vi\197\134\197\161 vi\197\134a m\196\147s j\
        \\197\171s vi\197\134i vi\197\134as mans tavs m\197\171su j\197\171su \197\161is \
        \\197\161\196\171 \197\161ie \197\161\196\171s tas t\196\129 tie t\196\129s \196\188oti\
        \ daudz maz labi jauns liels mazs visi viss nekas te tur tagad tad vienm\196\147r nekad",
       "Dabisk\196\129s valodas apstr\196\129de \196\188auj datoriem prec\196\171zi analiz\196\147t un\
        \ izprast latvie\197\161u valodas tekstus. Daudzas m\197\171sdienu sist\196\147mas izma\
        \nto statistisk\196\129s metodes, lai autom\196\129tiski atpaz\196\171tu v\196\129rdus,\
        \ teikumus un dokumentus da\197\190\196\129d\196\129s jom\196\129s.",
       "\196\129\196\147\196\163\196\171\196\183\196\188\197\134\197\171\196\141\197\161\197\190"),
      ("sq", "sqi", "Latn",
       "dhe n\195\171 t\195\171 me p\195\171r nga ose por sepse kur ku si \195\167far\195\171 kush q\
        \\195\171 \195\171sht\195\171 jan\195\171 ishte ishin kan\195\171 ka kam ke kemi keni u\
        \n\195\171 ti ai ajo ne ju ata ato ky kjo k\195\171ta k\195\171to nj\195\171 shum\
        \\195\171 mir\195\171 nuk gjith\195\171 \195\167do edhe vet\195\171m mund duhet sot tan\
        \i k\195\171tu atje para pas mbi n\195\171n midis pa kund\195\171r",
       "P\195\171rpunimi i gjuh\195\171s natyrore u mund\195\171son kompjuter\195\171ve t\195\171 anal\
        \izojn\195\171 dhe t\195\171 kuptojn\195\171 me sakt\195\171si tekstet e shkruara n\
        \\195\171 gjuh\195\171n shqipe. Shum\195\171 sisteme moderne p\195\171rdorin metoda sta\
        \tistikore p\195\171r t\195\171 njohur fjal\195\171t, fjalit\195\171 dhe dokumentet.",
       "\195\171\195\167"),
      ("mt", "mlt", "Latn",
       "il l tal fil bil mill g\196\167al ta ma li u huwa hija huma kien kienet kienu mhux ukoll i\
        \\197\188da g\196\167ax minn fuq ta\196\167t biex kif meta fejn dan din dawn kollha \
        \\196\167afna wie\196\167ed wa\196\167da jkun tkun ikun g\196\167andu g\196\167andha g\
        \\196\167andhom jien inti a\196\167na intom huma kul\196\167add xejn kollox hawn hemm i\
        \ssa qabel wara bejn ming\196\167ajr",
       "L-ippro\196\139essar tal-lingwa naturali jippermetti lill-kompjuters janalizzaw u jifhmu testi\
        \ miktuba bil-Malti bi pre\196\139i\197\188joni g\196\167olja. \196\166afna sistemi mod\
        \erni ju\197\188aw metodi statisti\196\139i biex jag\196\167rfu kliem, sentenzi u dokum\
        \enti b'mod awtomatiku.",
       "\196\167\196\161\196\139\197\188\195\160"),
      ("eo", "epo", "Latn",
       "la kaj de en al kun por pri per el sur sub sen sed a\197\173 \196\137ar ke kiu kio kie kiam ki\
        \el kial mi vi li \197\157i \196\157i ni ili mia via lia \197\157ia nia ilia estas esti\
        \s estos estus havas havis povas volas devas ne jes tre pli plej \196\137iuj \196\137iu\
        \ tio tiu tiuj \196\137i nun \196\137i tie tie \196\137iam neniam jam ankora\197\173 nu\
        \r",
       "Komputila traktado de naturaj lingvoj ebligas al sistemoj precize analizi kaj kompreni tekstoj\
        \n skribitajn en Esperanto. Multaj modernaj programoj uzas statistikajn metodojn por a\
        \\197\173tomate rekoni vortojn, frazojn kaj dokumentojn tutmonde.",
       "\196\137\196\157\196\165\196\181\197\157\197\173"),
      ("la", "lat", "Latn",
       "et in ad cum ex ab de per pro sub sed aut vel nam enim quod qui quae quid quis non est sunt er\
        \at erant fuit esse hic haec hoc ille illa illud ego tu nos vos is ea id eius eorum ear\
        \um omnis omnia nihil multum parum semper numquam nunc tunc iam etiam tamen autem igitu\
        \r ergo dum si nisi ut ne",
       "Tractatio sermonis naturalis sinit computatra textos Latinos cum magna subtilitate examinare a\
        \tque intellegere. Multae artes hodiernae rationibus statisticis utuntur ad verba, sent\
        \entias et libros celeriter cognoscendos.",
       ""),
      ("ru", "rus", "Cyrl",
       "\208\184 \208\178 \208\189\208\181 \208\189\208\176 \209\143 \208\177\209\139\209\130\209\140 \
        \\208\190\208\189 \209\129 \209\135\209\130\208\190 \208\176 \208\191\208\190 \209\141\
        \\209\130\208\190 \208\190\208\189\208\176 \209\141\209\130\208\190\209\130 \208\189\
        \\208\190 \208\190\208\189\208\184 \208\188\209\139 \208\186\208\176\208\186 \208\184\
        \\208\183 \209\131 \208\186\208\190\209\130\208\190\209\128\209\139\208\185 \209\130\
        \\208\190 \208\183\208\176 \209\129\208\178\208\190\208\185 \209\135\209\130\208\190 \
        \\208\178\208\181\209\129\209\140 \208\179\208\190\208\180 \208\190\209\130 \209\130\
        \\208\176\208\186 \208\190 \208\180\208\187\209\143 \209\130\209\139 \208\182\208\181 \
        \\208\178\209\129\208\181 \209\130\208\190\209\130 \208\188\208\190\209\135\209\140 \
        \\208\178\209\139 \209\135\208\181\208\187\208\190\208\178\208\181\208\186 \209\130\
        \\208\176\208\186\208\190\208\185 \208\181\208\179\208\190 \209\129\208\186\208\176\
        \\208\183\208\176\209\130\209\140 \209\130\208\190\208\187\209\140\208\186\208\190 \
        \\208\184\208\187\208\184 \208\181\209\137\209\145 \208\177\209\139 \209\129\208\181\
        \\208\177\209\143 \208\190\208\180\208\184\208\189 \208\186\208\176\208\186 \209\131\
        \\208\182\208\181 \208\180\208\190 \208\178\209\128\208\181\208\188\209\143 \208\181\
        \\209\129\208\187\208\184 \209\129\208\176\208\188 \208\186\208\190\208\179\208\180\
        \\208\176 \208\180\209\128\209\131\208\179\208\190\208\185 \208\178\208\190\209\130 \
        \\208\179\208\190\208\178\208\190\209\128\208\184\209\130\209\140 \208\189\208\176\
        \\209\136 \208\188\208\190\208\185 \208\183\208\189\208\176\209\130\209\140 \209\129\
        \\209\130\208\176\209\130\209\140 \208\191\209\128\208\184 \209\135\209\130\208\190\
        \\208\177\209\139 \208\180\208\181\208\187\208\190 \208\182\208\184\208\183\208\189\
        \\209\140 \208\186\209\130\208\190 \209\128\209\131\208\186\208\176 \208\190\209\135\
        \\208\181\208\189\209\140 \209\130\208\176\208\188 \208\191\208\190\209\130\208\190\
        \\208\188 \209\129\208\181\208\185\209\135\208\176\209\129 \208\183\208\180\208\181\
        \\209\129\209\140 \208\188\208\189\208\190\208\179\208\190 \208\189\209\131\208\182\
        \\208\189\208\190 \208\188\208\190\208\182\208\189\208\190 \208\189\208\190\208\178\
        \\209\139\208\185 \208\177\208\190\208\187\209\140\209\136\208\190\208\185 \208\179\
        \\208\190\209\128\208\190\208\180 \209\128\208\176\208\177\208\190\209\130\208\176 \
        \\209\129\209\130\209\128\208\176\208\189\208\176 \208\188\208\184\209\128 \208\187\
        \\209\142\208\180\208\184 \208\180\208\181\208\189\209\140",
       "\208\158\208\177\209\128\208\176\208\177\208\190\209\130\208\186\208\176 \208\181\209\129\
        \\209\130\208\181\209\129\209\130\208\178\208\181\208\189\208\189\208\190\208\179\
        \\208\190 \209\143\208\183\209\139\208\186\208\176 \208\191\208\190\208\183\208\178\
        \\208\190\208\187\209\143\208\181\209\130 \208\186\208\190\208\188\208\191\209\140\
        \\209\142\209\130\208\181\209\128\208\176\208\188 \209\130\208\190\209\135\208\189\
        \\208\190 \208\176\208\189\208\176\208\187\208\184\208\183\208\184\209\128\208\190\
        \\208\178\208\176\209\130\209\140 \208\184 \208\191\208\190\208\189\208\184\208\188\
        \\208\176\209\130\209\140 \209\130\208\181\208\186\209\129\209\130\209\139 \208\189\
        \\208\176 \209\128\209\131\209\129\209\129\208\186\208\190\208\188 \209\143\208\183\
        \\209\139\208\186\208\181. \208\156\208\189\208\190\208\179\208\184\208\181 \209\129\
        \\208\190\208\178\209\128\208\181\208\188\208\181\208\189\208\189\209\139\208\181 \
        \\209\129\208\184\209\129\209\130\208\181\208\188\209\139 \208\184\209\129\208\191\
        \\208\190\208\187\209\140\208\183\209\131\209\142\209\130 \209\129\209\130\208\176\
        \\209\130\208\184\209\129\209\130\208\184\209\135\208\181\209\129\208\186\208\184\
        \\208\181 \208\188\208\181\209\130\208\190\208\180\209\139 \208\180\208\187\209\143 \
        \\208\176\208\178\209\130\208\190\208\188\208\176\209\130\208\184\209\135\208\181\
        \\209\129\208\186\208\190\208\179\208\190 \209\128\208\176\209\129\208\191\208\190\
        \\208\183\208\189\208\176\208\178\208\176\208\189\208\184\209\143 \209\129\208\187\
        \\208\190\208\178, \208\191\209\128\208\181\208\180\208\187\208\190\208\182\208\181\
        \\208\189\208\184\208\185, \208\180\208\190\208\186\209\131\208\188\208\181\208\189\
        \\209\130\208\190\208\178 \208\184 \208\189\208\176\209\131\209\135\208\189\209\139\
        \\209\133 \208\186\208\189\208\184\208\179.",
       "\209\139\209\141\209\145\209\138\209\137"),
      ("uk", "ukr", "Cyrl",
       "\209\150 \208\178 \208\189\208\181 \208\189\208\176 \209\143 \208\177\209\131\209\130\208\184 \
        \\208\178\209\150\208\189 \208\183 \209\137\208\190 \208\176 \208\191\208\190 \209\134\
        \\208\181 \208\178\208\190\208\189\208\176 \209\134\208\181\208\185 \208\176\208\187\
        \\208\181 \208\178\208\190\208\189\208\184 \208\188\208\184 \209\143\208\186 \209\150\
        \\208\183 \209\131 \209\143\208\186\208\184\208\185 \209\130\208\190 \208\183\208\176 \
        \\209\129\208\178\209\150\208\185 \209\131\208\178\208\181\209\129\209\140 \209\128\
        \\209\150\208\186 \208\178\209\150\208\180 \209\130\208\176\208\186 \208\191\209\128\
        \\208\190 \208\180\208\187\209\143 \209\130\208\184 \208\182 \209\131\209\129\208\181 \
        \\209\130\208\190\208\185 \208\188\208\190\208\179\209\130\208\184 \208\178\208\184 \
        \\208\187\209\142\208\180\208\184\208\189\208\176 \209\130\208\176\208\186\208\184\
        \\208\185 \208\185\208\190\208\179\208\190 \209\129\208\186\208\176\208\183\208\176\
        \\209\130\208\184 \209\130\209\150\208\187\209\140\208\186\208\184 \208\176\208\177\
        \\208\190 \209\137\208\181 \208\177\208\184 \209\129\208\181\208\177\208\181 \208\190\
        \\208\180\208\184\208\189 \208\178\208\182\208\181 \208\180\208\190 \209\135\208\176\
        \\209\129 \209\143\208\186\209\137\208\190 \209\129\208\176\208\188 \208\186\208\190\
        \\208\187\208\184 \209\150\208\189\209\136\208\184\208\185 \208\190\209\129\209\140 \
        \\208\179\208\190\208\178\208\190\209\128\208\184\209\130\208\184 \208\189\208\176\
        \\209\136 \208\188\209\150\208\185 \208\183\208\189\208\176\209\130\208\184 \209\129\
        \\209\130\208\176\209\130\208\184 \208\191\209\128\208\184 \209\137\208\190\208\177 \
        \\209\129\208\191\209\128\208\176\208\178\208\176 \208\182\208\184\209\130\209\130\
        \\209\143 \209\133\209\130\208\190 \209\128\209\131\208\186\208\176 \208\180\209\131\
        \\208\182\208\181 \209\130\208\176\208\188 \208\191\208\190\209\130\209\150\208\188 \
        \\208\183\208\176\209\128\208\176\208\183 \209\130\209\131\209\130 \208\177\208\176\
        \\208\179\208\176\209\130\208\190 \208\191\208\190\209\130\209\128\209\150\208\177\
        \\208\189\208\190 \208\188\208\190\208\182\208\189\208\176 \208\189\208\190\208\178\
        \\208\184\208\185 \208\178\208\181\208\187\208\184\208\186\208\184\208\185 \208\188\
        \\209\150\209\129\209\130\208\190 \209\128\208\190\208\177\208\190\209\130\208\176 \
        \\208\186\209\128\208\176\209\151\208\189\208\176 \209\129\208\178\209\150\209\130 \
        \\208\187\209\142\208\180\208\184 \208\180\208\181\208\189\209\140",
       "\208\158\208\177\209\128\208\190\208\177\208\186\208\176 \208\191\209\128\208\184\209\128\
        \\208\190\208\180\208\189\208\190\209\151 \208\188\208\190\208\178\208\184 \208\180\
        \\208\176\209\148 \208\183\208\188\208\190\208\179\209\131 \208\186\208\190\208\188\
        \\208\191'\209\142\209\130\208\181\209\128\208\176\208\188 \209\130\208\190\209\135\
        \\208\189\208\190 \208\176\208\189\208\176\208\187\209\150\208\183\209\131\208\178\
        \\208\176\209\130\208\184 \209\130\208\176 \209\128\208\190\208\183\209\131\208\188\
        \\209\150\209\130\208\184 \209\130\208\181\208\186\209\129\209\130\208\184 \209\131\
        \\208\186\209\128\208\176\209\151\208\189\209\129\209\140\208\186\208\190\209\142 \
        \\208\188\208\190\208\178\208\190\209\142. \208\145\208\176\208\179\208\176\209\130\
        \\208\190 \209\129\209\131\209\135\208\176\209\129\208\189\208\184\209\133 \209\129\
        \\208\184\209\129\209\130\208\181\208\188 \208\178\208\184\208\186\208\190\209\128\
        \\208\184\209\129\209\130\208\190\208\178\209\131\209\142\209\130\209\140 \209\129\
        \\209\130\208\176\209\130\208\184\209\129\209\130\208\184\209\135\208\189\209\150 \
        \\208\188\208\181\209\130\208\190\208\180\208\184 \208\180\208\187\209\143 \208\176\
        \\208\178\209\130\208\190\208\188\208\176\209\130\208\184\209\135\208\189\208\190\
        \\208\179\208\190 \209\128\208\190\208\183\208\191\209\150\208\183\208\189\208\176\
        \\208\178\208\176\208\189\208\189\209\143 \209\129\208\187\209\150\208\178, \209\128\
        \\208\181\209\135\208\181\208\189\209\140, \208\180\208\190\208\186\209\131\208\188\
        \\208\181\208\189\209\130\209\150\208\178 \209\130\208\176 \208\189\208\176\209\131\
        \\208\186\208\190\208\178\208\184\209\133 \208\186\208\189\208\184\208\182\208\190\
        \\208\186.",
       "\209\150\209\151\209\148\210\145"),
      ("be", "bel", "Cyrl",
       "\209\150 \209\158 \208\189\208\181 \208\189\208\176 \209\143 \208\177\209\139\209\134\209\140 \
        \\209\145\208\189 \208\183 \209\136\209\130\208\190 \208\176 \208\191\208\176 \208\179\
        \\209\141\209\130\208\176 \209\143\208\189\208\176 \208\179\209\141\209\130\209\139 \
        \\208\176\208\187\208\181 \209\143\208\189\209\139 \208\188\209\139 \209\143\208\186 \
        \\208\183 \209\131 \209\143\208\186\209\150 \209\130\208\190 \208\183\208\176 \209\129\
        \\208\178\208\190\208\185 \209\131\208\178\208\181\209\129\209\140 \208\179\208\190\
        \\208\180 \208\176\208\180 \209\130\208\176\208\186 \208\191\209\128\208\176 \208\180\
        \\208\187\209\143 \209\130\209\139 \208\182 \209\131\209\129\209\145 \209\130\208\190\
        \\208\185 \208\188\208\176\208\179\209\135\209\139 \208\178\209\139 \209\135\208\176\
        \\208\187\208\176\208\178\208\181\208\186 \209\130\208\176\208\186\209\150 \209\143\
        \\208\179\208\190 \209\129\208\186\208\176\208\183\208\176\209\134\209\140 \209\130\
        \\208\190\208\187\209\140\208\186\209\150 \208\176\208\177\208\190 \209\143\209\136\
        \\209\135\209\141 \208\177 \209\129\209\143\208\177\208\181 \208\176\208\180\208\183\
        \\209\150\208\189 \209\131\208\182\208\190 \208\180\208\176 \209\135\208\176\209\129 \
        \\208\186\208\176\208\187\209\150 \209\129\208\176\208\188 \209\150\208\189\209\136\
        \\209\139 \208\178\208\190\209\129\209\140 \208\179\208\176\208\178\208\176\209\128\
        \\209\139\209\134\209\140 \208\189\208\176\209\136 \208\188\208\190\208\185 \208\178\
        \\208\181\208\180\208\176\209\134\209\140 \209\129\209\130\208\176\209\134\209\140 \
        \\208\191\209\128\209\139 \208\186\208\176\208\177 \209\129\208\191\209\128\208\176\
        \\208\178\208\176 \208\182\209\139\209\134\209\134\209\145 \209\133\209\130\208\190 \
        \\209\128\209\131\208\186\208\176 \208\178\208\181\208\187\209\140\208\188\209\150 \
        \\209\130\208\176\208\188 \208\191\208\190\209\130\209\139\208\188 \208\183\208\176\
        \\209\128\208\176\208\183 \209\130\209\131\209\130 \209\136\208\188\208\176\209\130 \
        \\209\130\209\128\209\141\208\177\208\176 \208\188\208\190\208\182\208\189\208\176 \
        \\208\189\208\190\208\178\209\139 \208\178\209\143\208\187\209\150\208\186\209\150 \
        \\208\179\208\190\209\128\208\176\208\180 \208\191\209\128\208\176\209\134\208\176 \
        \\208\186\209\128\208\176\209\150\208\189\208\176 \209\129\208\178\208\181\209\130 \
        \\208\187\209\142\208\180\208\183\209\150 \208\180\208\183\208\181\208\189\209\140",
       "\208\144\208\191\209\128\208\176\209\134\208\190\209\158\208\186\208\176 \208\189\208\176\
        \\209\130\209\131\209\128\208\176\208\187\209\140\208\189\208\176\208\185 \208\188\
        \\208\190\208\178\209\139 \208\180\208\176\208\183\208\178\208\176\208\187\209\143\
        \\208\181 \208\186\208\176\208\188\208\191'\209\142\209\130\208\176\209\128\208\176\
        \\208\188 \208\180\208\176\208\186\208\187\208\176\208\180\208\189\208\176 \208\176\
        \\208\189\208\176\208\187\209\150\208\183\208\176\208\178\208\176\209\134\209\140 \
        \\209\150 \209\128\208\176\208\183\209\131\208\188\208\181\209\134\209\140 \209\130\
        \\209\141\208\186\209\129\209\130\209\139 \208\189\208\176 \208\177\208\181\208\187\
        \\208\176\209\128\209\131\209\129\208\186\208\176\208\185 \208\188\208\190\208\178\
        \\208\181. \208\156\208\189\208\190\208\179\209\150\209\143 \209\129\209\131\209\135\
        \\208\176\209\129\208\189\209\139\209\143 \209\129\209\150\209\129\209\130\209\141\
        \\208\188\209\139 \208\178\209\139\208\186\208\176\209\128\209\139\209\129\209\130\
        \\208\190\209\158\208\178\208\176\209\142\209\134\209\140 \209\129\209\130\208\176\
        \\209\130\209\139\209\129\209\130\209\139\209\135\208\189\209\139\209\143 \208\188\
        \\208\181\209\130\208\176\208\180\209\139 \208\180\208\187\209\143 \208\176\209\158\
        \\209\130\208\176\208\188\208\176\209\130\209\139\209\135\208\189\208\176\208\179\
        \\208\176 \209\128\208\176\209\129\208\191\208\176\208\183\208\189\208\176\208\178\
        \\208\176\208\189\208\189\209\143 \209\129\208\187\208\190\209\158, \209\129\208\186\
        \\208\176\208\183\208\176\209\158 \209\150 \208\180\208\176\208\186\209\131\208\188\
        \\208\181\208\189\209\130\208\176\209\158.",
       "\209\158\209\150"),
      ("bg", "bul", "Cyrl",
       "\208\184 \208\178 \208\189\208\176 \208\180\208\176 \209\129\208\181 \208\183\208\176 \208\190\
        \\209\130 \208\191\208\190 \209\129 \208\180\208\190 \209\135\208\181 \208\189\208\181 \
        \\208\181 \209\129\208\176 \208\177\208\184 \209\137\208\181 \208\176 \208\189\208\190 \
        \\208\184\208\187\208\184 \208\176\208\186\208\190 \208\186\208\176\209\130\208\190 \
        \\208\191\209\128\208\184 \208\189\208\176\208\180 \208\191\208\190\208\180 \208\191\
        \\209\128\208\181\208\180 \209\129\208\187\208\181\208\180 \208\188\208\181\208\182\
        \\208\180\209\131 \208\191\209\128\208\181\208\183 \208\186\209\138\208\188 \208\177\
        \\208\181\208\183 \209\129\208\176\208\188\208\190 \208\188\208\189\208\190\208\179\
        \\208\190 \208\189\208\176\208\185 \208\176\208\183 \209\130\208\184 \209\130\208\190\
        \\208\185 \209\130\209\143 \209\130\208\190 \208\189\208\184\208\181 \208\178\208\184\
        \\208\181 \209\130\208\181 \208\188\208\184 \209\130\208\184 \208\188\209\131 \208\185 \
        \\208\189\208\184 \208\178\208\184 \208\184\208\188 \208\188\208\190\208\185 \209\130\
        \\208\178\208\190\208\185 \208\189\208\176\209\136 \208\178\208\176\209\136 \209\130\
        \\208\190\208\183\208\184 \209\130\208\176\208\183\208\184 \209\130\208\190\208\178\
        \\208\176 \209\130\208\181\208\183\208\184 \208\190\208\189\208\183\208\184 \208\190\
        \\208\189\208\176\208\183\208\184 \208\190\208\189\208\190\208\178\208\176 \208\190\
        \\208\189\208\181\208\183\208\184 \208\186\208\190\208\185 \208\186\208\190\209\143 \
        \\208\186\208\190\208\181 \208\186\208\190\208\184 \208\186\208\176\208\186\209\138\
        \\208\178 \208\186\208\176\208\186\208\178\208\176 \208\186\208\176\208\186\208\178\
        \\208\190 \208\186\208\176\208\186\208\178\208\184",
       "\208\158\208\177\209\128\208\176\208\177\208\190\209\130\208\186\208\176\209\130\208\176 \
        \\208\189\208\176 \208\181\209\129\209\130\208\181\209\129\209\130\208\178\208\181\
        \\208\189 \208\181\208\183\208\184\208\186 \208\191\208\190\208\183\208\178\208\190\
        \\208\187\209\143\208\178\208\176 \208\189\208\176 \208\186\208\190\208\188\208\191\
        \\209\142\209\130\209\128\208\184\209\130\208\181 \209\130\208\190\209\135\208\189\
        \\208\190 \208\180\208\176 \208\176\208\189\208\176\208\187\208\184\208\183\208\184\
        \\209\128\208\176\209\130 \208\184 \209\128\208\176\208\183\208\177\208\184\209\128\
        \\208\176\209\130 \209\130\208\181\208\186\209\129\209\130\208\190\208\178\208\181 \
        \\208\189\208\176 \208\177\209\138\208\187\208\179\208\176\209\128\209\129\208\186\
        \\208\184 \208\181\208\183\208\184\208\186. \208\156\208\189\208\190\208\179\208\190 \
        \\209\129\209\138\208\178\209\128\208\181\208\188\208\181\208\189\208\189\208\184 \
        \\209\129\208\184\209\129\209\130\208\181\208\188\208\184 \208\184\208\183\208\191\
        \\208\190\208\187\208\183\208\178\208\176\209\130 \209\129\209\130\208\176\209\130\
        \\208\184\209\129\209\130\208\184\209\135\208\181\209\129\208\186\208\184 \208\188\
        \\208\181\209\130\208\190\208\180\208\184 \208\183\208\176 \208\176\208\178\209\130\
        \\208\190\208\188\208\176\209\130\208\184\209\135\208\189\208\190 \209\128\208\176\
        \\208\183\208\191\208\190\208\183\208\189\208\176\208\178\208\176\208\189\208\181 \
        \\208\189\208\176 \208\180\209\131\208\188\208\184, \208\184\208\183\209\128\208\181\
        \\209\135\208\181\208\189\208\184\209\143 \208\184 \208\180\208\190\208\186\209\131\
        \\208\188\208\181\208\189\209\130\208\184.",
       "\209\138\209\137"),
      ("mk", "mkd", "Cyrl",
       "\208\184 \208\178\208\190 \208\189\208\176 \208\183\208\176 \209\129\208\190 \208\190\208\180 \
        \\208\180\208\190 \208\191\208\190 \208\180\208\176 \208\189\208\181 \209\129\208\181 \
        \\208\181 \208\177\208\181\209\136\208\181 \208\177\208\181\208\176 \209\156\208\181 \
        \\208\184\208\188\208\176 \208\189\208\181\208\188\208\176 \208\188\208\190\208\182\
        \\208\181 \209\130\209\128\208\181\208\177\208\176 \208\186\208\190\209\152 \208\186\
        \\208\190\209\152\208\176 \208\186\208\190\208\181 \208\186\208\190\208\184 \209\136\
        \\209\130\208\190 \208\186\208\176\208\180\208\181 \208\186\208\190\208\179\208\176 \
        \\208\186\208\176\208\186\208\190 \208\183\208\190\209\136\209\130\208\190 \208\190\
        \\208\178\208\176 \209\130\208\190\208\176 \209\130\208\184\208\181 \208\189\208\184\
        \\208\181 \208\178\208\184\208\181 \209\152\208\176\209\129 \209\130\208\184 \209\130\
        \\208\190\209\152 \209\130\208\176\208\176 \208\188\208\189\208\190\208\179\209\131 \
        \\208\188\208\176\208\187\208\186\209\131 \208\180\208\190\208\177\209\128\208\190 \
        \\208\189\208\190\208\178\208\190 \208\179\208\190\208\187\208\181\208\188 \208\188\
        \\208\176\208\187 \208\184\208\187\208\184 \208\189\208\190 \209\130\209\131\208\186\
        \\209\131 \208\183\208\176\209\130\208\190\208\176 \209\136\209\130\208\190 \208\176\
        \\208\186\208\190 \208\180\208\190\208\180\208\181\208\186\208\176 \208\191\209\128\
        \\208\181\208\180 \208\191\208\190\209\129\208\187\208\181 \208\177\208\181\208\183 \
        \\208\188\208\181\209\147\209\131 \208\191\209\128\208\181\208\186\209\131 \208\186\
        \\208\190\208\189 \209\129\208\176\208\188\208\190 \208\178\208\181\209\156\208\181 \
        \\209\131\209\136\209\130\208\181",
       "\208\158\208\177\209\128\208\176\208\177\208\190\209\130\208\186\208\176\209\130\208\176 \
        \\208\189\208\176 \208\191\209\128\208\184\209\128\208\190\208\180\208\181\208\189 \
        \\209\152\208\176\208\183\208\184\208\186 \208\184\208\188 \208\190\208\178\208\190\
        \\208\183\208\188\208\190\208\182\209\131\208\178\208\176 \208\189\208\176 \208\186\
        \\208\190\208\188\208\191\209\152\209\131\209\130\208\181\209\128\208\184\209\130\
        \\208\181 \209\130\208\190\209\135\208\189\208\190 \208\180\208\176 \208\176\208\189\
        \\208\176\208\187\208\184\208\183\208\184\209\128\208\176\208\176\209\130 \208\184 \
        \\209\128\208\176\208\183\208\177\208\184\209\128\208\176\208\176\209\130 \209\130\
        \\208\181\208\186\209\129\209\130\208\190\208\178\208\184 \208\189\208\176 \208\188\
        \\208\176\208\186\208\181\208\180\208\190\208\189\209\129\208\186\208\184 \209\152\
        \\208\176\208\183\208\184\208\186. \208\156\208\189\208\190\208\179\209\131 \209\129\
        \\208\190\208\178\209\128\208\181\208\188\208\181\208\189\208\184 \209\129\208\184\
        \\209\129\209\130\208\181\208\188\208\184 \208\186\208\190\209\128\208\184\209\129\
        \\209\130\208\176\209\130 \209\129\209\130\208\176\209\130\208\184\209\129\209\130\
        \\208\184\209\135\208\186\208\184 \208\188\208\181\209\130\208\190\208\180\208\184 \
        \\208\183\208\176 \208\176\208\178\209\130\208\190\208\188\208\176\209\130\209\129\
        \\208\186\208\190 \208\191\209\128\208\181\208\191\208\190\208\183\208\189\208\176\
        \\208\178\208\176\209\154\208\181 \208\189\208\176 \208\183\208\177\208\190\209\128\
        \\208\190\208\178\208\184, \209\128\208\181\209\135\208\181\208\189\208\184\209\134\
        \\208\184 \208\184 \208\180\208\190\208\186\209\131\208\188\208\181\208\189\209\130\
        \\208\184.",
       "\209\156\209\147\209\149\209\152\209\153\209\154\209\159"),
      ("kk", "kaz", "Cyrl",
       "\208\182\211\153\208\189\208\181 \208\188\208\181\208\189 \208\177\208\181\208\189 \208\191\
        \\208\181\208\189 \210\175\209\136\209\150\208\189 \209\130\209\131\209\128\208\176\
        \\208\187\209\139 \208\177\210\177\208\187 \208\190\208\187 \208\190\209\129\209\139 \
        \\209\129\208\190\208\187 \208\177\209\150\209\128 \208\181\208\186\209\150 \210\175\
        \\209\136 \208\186\211\169\208\191 \208\176\208\183 \211\169\209\130\208\181 \208\182\
        \\208\176\210\155\209\129\209\139 \210\175\208\187\208\186\208\181\208\189 \208\186\
        \\209\150\209\136\209\150 \208\182\208\176\210\163\208\176 \208\181\209\129\208\186\
        \\209\150 \209\129\208\181\208\189 \209\129\209\150\208\183 \208\177\209\150\208\183 \
        \\208\190\208\187\208\176\209\128 \208\177\208\176\209\128 \208\182\208\190\210\155 \
        \\208\181\208\188\208\181\209\129 \208\177\208\190\208\187\208\180\209\139 \208\177\
        \\208\190\208\187\208\176\208\180\209\139 \208\180\208\181\208\191 \208\177\209\150\
        \\209\128\208\176\210\155 \209\129\208\181\208\177\208\181\208\177\209\150 \208\181\
        \\208\179\208\181\209\128 \208\189\208\181\208\188\208\181\209\129\208\181 \208\189\
        \\208\181 \208\186\209\150\208\188 \210\155\208\176\208\185\208\180\208\176 \210\155\
        \\208\176\208\187\208\176\208\185 \210\155\208\176\209\136\208\176\208\189 \208\189\
        \\208\181\208\179\208\181 \211\169\208\183\209\150 \208\177\209\150\209\128\208\179\
        \\208\181 \208\180\208\181\208\185\209\150\208\189 \208\186\208\181\208\185\209\150\
        \\208\189 \208\176\209\128\208\176\209\129\209\139\208\189\208\180\208\176 \208\176\
        \\209\128\210\155\209\139\208\187\209\139 \210\155\208\176\208\183\208\176\210\155 \
        \\209\130\209\150\208\187\209\150 \210\155\208\176\208\187\208\176 \208\176\208\180\
        \\208\176\208\188 \208\186\209\150\209\130\208\176\208\191 \209\131\208\176\210\155\
        \\209\139\209\130 \208\186\210\175\208\189 \208\182\209\139\208\187",
       "\208\162\208\176\208\177\208\184\210\147\208\184 \209\130\209\150\208\187\208\180\209\150 \
        \\211\169\210\163\208\180\208\181\209\131 \208\186\208\190\208\188\208\191\209\140\
        \\209\142\209\130\208\181\209\128\208\187\208\181\209\128\208\179\208\181 \210\155\
        \\208\176\208\183\208\176\210\155 \209\130\209\150\208\187\209\150\208\189\208\180\
        \\208\181\208\179\209\150 \208\188\211\153\209\130\209\150\208\189\208\180\208\181\
        \\209\128\208\180\209\150 \208\180\211\153\208\187 \209\130\208\176\208\187\208\180\
        \\208\176\209\131\210\147\208\176 \208\182\211\153\208\189\208\181 \209\130\210\175\
        \\209\129\209\150\208\189\209\131\208\179\208\181 \208\188\210\175\208\188\208\186\
        \\209\150\208\189\208\180\209\150\208\186 \208\177\208\181\209\128\208\181\208\180\
        \\209\150. \210\154\208\176\208\183\209\150\209\128\208\179\209\150 \208\183\208\176\
        \\208\188\208\176\208\189\210\147\209\139 \208\186\211\169\208\191\209\130\208\181\
        \\208\179\208\181\208\189 \208\182\210\175\208\185\208\181\208\187\208\181\209\128 \
        \\209\129\211\169\208\183\208\180\208\181\209\128\208\180\209\150, \209\129\211\169\
        \\208\185\208\187\208\181\208\188\208\180\208\181\209\128\208\180\209\150 \208\182\
        \\211\153\208\189\208\181 \210\155\210\177\208\182\208\176\209\130\209\130\208\176\
        \\209\128\208\180\209\139 \208\176\208\178\209\130\208\190\208\188\208\176\209\130\
        \\209\130\209\139 \209\130\210\175\209\128\208\180\208\181 \208\176\208\189\209\139\
        \\210\155\209\130\208\176\209\131 \210\175\209\136\209\150\208\189 \209\129\209\130\
        \\208\176\209\130\208\184\209\129\209\130\208\184\208\186\208\176\208\187\209\139\
        \\210\155 \211\153\208\180\209\150\209\129\209\130\208\181\209\128\208\180\209\150 \
        \\210\155\208\190\208\187\208\180\208\176\208\189\208\176\208\180\209\139.",
       "\211\153\210\147\210\155\210\163\210\177\210\187\209\150\211\169\210\175"),
      ("mn", "mon", "Cyrl",
       "\208\177\208\176 \208\177\211\169\208\179\211\169\211\169\208\180 \208\177\208\190\208\187\
        \\208\190\208\189 \208\177\208\190\208\187 \208\189\209\140 \209\141\208\189\209\141 \
        \\209\130\209\141\209\128 \209\141\208\180\208\179\209\141\209\141\209\128 \209\130\
        \\209\141\208\180\208\179\209\141\209\141\209\128 \208\189\209\141\208\179 \209\133\
        \\208\190\209\145\209\128 \208\179\209\131\209\128\208\176\208\178 \208\188\208\176\
        \\209\136 \208\184\209\133 \208\177\208\176\208\179\208\176 \209\129\208\176\208\185\
        \\208\189 \208\188\209\131\209\131 \209\136\208\184\208\189\209\141 \209\133\209\131\
        \\209\131\209\135\208\184\208\189 \209\130\208\190\208\188 \208\182\208\184\208\182\
        \\208\184\208\179 \208\177\208\184 \209\135\208\184 \209\130\208\176 \208\177\208\184\
        \\208\180 \209\130\208\176 \208\189\208\176\209\128 \209\130\209\141\208\180 \208\177\
        \\208\176\208\185\208\189\208\176 \208\177\208\176\208\185\209\129\208\176\208\189 \
        \\208\177\208\176\208\185\209\133 \208\177\208\190\208\187\208\189\208\190 \209\142\
        \\208\188 \208\179\209\141\208\182 \208\179\209\141\209\133\208\180\209\141\209\141 \
        \\209\131\209\135\208\184\209\128 \208\189\209\140 \209\133\209\141\209\128\209\141\
        \\208\178 \209\141\209\129\208\178\209\141\208\187 \209\142\209\131 \209\133\209\141\
        \\208\189 \209\133\208\176\208\176\208\189\208\176 \209\143\208\176\208\182 \209\133\
        \\209\141\208\183\209\141\209\141 \209\143\208\176\208\179\208\176\208\176\208\180 \
        \\211\169\211\169\209\128\211\169\211\169 \209\133\208\176\208\188\209\130 \209\133\
        \\210\175\209\128\209\130\209\141\208\187 \208\180\208\176\209\128\208\176\208\176 \
        \\211\169\208\188\208\189\211\169 \209\133\208\190\208\190\209\128\208\190\208\189\
        \\208\180 \208\180\208\176\208\188\208\182\209\131\209\131\208\187\208\176\208\189 \
        \\208\188\208\190\208\189\208\179\208\190\208\187 \209\133\209\141\208\187 \209\133\
        \\208\190\209\130 \209\133\210\175\208\189 \208\189\208\190\208\188 \209\134\208\176\
        \\208\179 \211\169\208\180\211\169\209\128 \208\182\208\184\208\187",
       "\208\145\208\176\208\185\208\179\208\176\208\187\208\184\208\185\208\189 \209\133\209\141\
        \\208\187 \208\177\208\190\208\187\208\190\208\178\209\129\209\128\209\131\209\131\
        \\208\187\208\176\208\187\209\130 \208\189\209\140 \208\186\208\190\208\188\208\191\
        \\209\140\209\142\209\130\208\181\209\128\209\130 \208\188\208\190\208\189\208\179\
        \\208\190\208\187 \209\133\209\141\208\187 \208\180\209\141\209\141\209\128\209\133 \
        \\208\177\208\184\209\135\208\178\209\141\209\128\208\184\208\185\208\179 \208\189\
        \\208\176\209\128\208\184\208\185\208\178\209\135\208\187\208\176\208\189 \209\136\
        \\208\184\208\189\208\182\208\184\208\187\208\182 \208\190\208\185\208\187\208\179\
        \\208\190\209\133 \208\177\208\190\208\187\208\190\208\188\208\182\208\184\208\185\
        \\208\179 \208\190\208\187\208\179\208\190\208\180\208\190\208\179. \208\158\209\128\
        \\209\135\208\184\208\189 \210\175\208\181\208\184\208\185\208\189 \208\190\208\187\
        \\208\190\208\189 \209\129\208\184\209\129\209\130\208\181\208\188 \210\175\208\179, \
        \\211\169\208\179\210\175\210\175\208\187\208\177\209\141\209\128 \208\177\208\190\
        \\208\187\208\190\208\189 \208\177\208\176\209\128\208\184\208\188\209\130 \208\177\
        \\208\184\209\135\208\179\208\184\208\185\208\179 \208\176\208\178\209\130\208\190\
        \\208\188\208\176\209\130\208\176\208\176\209\128 \209\130\208\176\208\189\208\184\
        \\209\133\208\180\208\176\208\176 \209\129\209\130\208\176\209\130\208\184\209\129\
        \\209\130\208\184\208\186 \208\176\209\128\208\179\209\131\209\131\208\180\209\139\
        \\208\179 \211\169\209\128\208\179\211\169\208\189 \208\176\209\136\208\184\208\179\
        \\208\187\208\176\208\180\208\176\208\179.",
       "\211\169\210\175"),
      ("el", "ell", "Grek",
       "\206\191 \206\183 \207\132\206\191 \206\191\206\185 \207\132\206\177 \207\132\206\191\207\133 \
        \\207\132\206\183\207\130 \207\132\207\137\206\189 \207\132\206\191\206\189 \207\132\
        \\206\183\206\189 \207\132\206\191\207\133\207\130 \207\132\206\185\207\130 \206\173\
        \\206\189\206\177 \206\188\206\185\206\177 \206\173\206\189\206\177\207\130 \206\177\
        \\207\128\207\140 \207\131\206\181 \206\188\206\181 \206\179\206\185\206\177 \207\128\
        \\207\129\206\191\207\130 \206\186\206\177\207\132\206\172 \206\188\206\181\207\132\
        \\206\172 \207\128\206\177\207\129\206\172 \206\180\206\185\206\172 \207\131\207\133\
        \\206\189 \206\186\206\177\206\185 \206\174 \206\177\206\187\206\187\206\172 \207\140\
        \\206\188\207\137\207\130 \206\180\206\185\207\140\207\132\206\185 \206\179\206\185\
        \\206\177\207\132\206\175 \206\177\206\189 \207\140\207\132\206\177\206\189 \206\186\
        \\206\177\206\184\207\142\207\130 \206\181\206\189\207\142 \207\128\207\129\206\185\
        \\206\189 \206\188\206\173\207\135\207\129\206\185 \207\128\206\191\207\133 \207\140\
        \\207\132\206\185 \207\128\207\137\207\130 \207\132\206\185 \207\128\206\191\206\185\
        \\206\191\207\130 \207\128\206\191\206\185\206\177 \207\128\206\191\206\185\206\191 \
        \\207\128\206\191\207\141 \207\128\207\140\207\132\206\181 \206\181\206\175\206\189\
        \\206\177\206\185 \206\174\207\132\206\177\206\189 \206\184\206\177 \206\173\207\135\
        \\206\181\206\185 \206\173\207\135\206\191\207\133\206\189 \206\181\206\175\206\188\
        \\206\177\206\185 \206\181\206\175\207\131\206\177\206\185 \206\181\206\175\206\188\
        \\206\177\207\131\207\132\206\181",
       "\206\151 \206\181\207\128\206\181\206\190\206\181\207\129\206\179\206\177\207\131\206\175\
        \\206\177 \207\134\207\133\207\131\206\185\206\186\206\174\207\130 \206\179\206\187\
        \\207\142\207\131\207\131\206\177\207\130 \206\181\207\128\206\185\207\132\207\129\
        \\206\173\207\128\206\181\206\185 \207\131\207\132\206\191\207\133\207\130 \207\133\
        \\207\128\206\191\206\187\206\191\206\179\206\185\207\131\207\132\206\173\207\130 \
        \\206\189\206\177 \206\177\206\189\206\177\206\187\207\141\206\191\207\133\206\189 \
        \\206\186\206\177\206\185 \206\189\206\177 \206\186\206\177\207\132\206\177\206\189\
        \\206\191\206\191\207\141\206\189 \206\186\206\181\206\175\206\188\206\181\206\189\
        \\206\177 \206\179\207\129\206\177\206\188\206\188\206\173\206\189\206\177 \207\131\
        \\207\132\206\177 \206\181\206\187\206\187\206\183\206\189\206\185\206\186\206\172 \
        \\206\188\206\181 \206\177\206\186\207\129\206\175\206\178\206\181\206\185\206\177.",
       "\206\177\206\181\206\183\206\185\206\191\207\133\207\137\206\172\206\173\206\174\206\175\
        \\207\140\207\141\207\142"),
      ("ar", "ara", "Arab",
       "\217\129\217\138 \217\133\217\134 \216\185\217\132\217\137 \216\165\217\132\217\137 \216\185\
        \\217\134 \217\133\216\185 \217\135\216\176\216\167 \217\135\216\176\217\135 \216\176\
        \\217\132\217\131 \216\170\217\132\217\131 \216\167\217\132\216\170\217\138 \216\167\
        \\217\132\216\176\217\138 \216\167\217\132\216\176\217\138\217\134 \217\133\216\167 \
        \\217\132\216\167 \217\132\217\133 \217\132\217\134 \216\165\217\134 \216\163\217\134 \
        \\216\163\217\136 \216\171\217\133 \216\173\216\170\217\137 \217\130\216\175 \217\131\
        \\216\167\217\134 \217\131\216\167\217\134\216\170 \217\138\217\131\217\136\217\134 \
        \\217\135\217\136 \217\135\217\138 \217\135\217\133 \216\163\217\134\216\167 \217\134\
        \\216\173\217\134 \216\163\217\134\216\170 \217\131\217\133\216\167 \217\132\217\131\
        \\217\134 \216\168\217\132 \216\165\216\176\216\167 \216\173\217\138\216\171 \217\131\
        \\217\132 \216\168\216\185\216\182 \216\168\217\138\217\134 \216\170\216\173\216\170 \
        \\217\129\217\136\217\130 \217\130\216\168\217\132 \216\168\216\185\216\175 \216\163\
        \\217\133\216\167\217\133 \216\174\217\132\217\129 \216\175\217\136\217\134 \216\186\
        \\217\138\216\177 \216\185\217\134\216\175 \217\132\216\175\217\137 \217\133\217\134\
        \\216\176 \216\174\217\132\216\167\217\132 \216\173\217\136\217\132 \216\182\216\175 \
        \\217\134\216\173\217\136 \216\185\216\168\216\177 \217\133\216\171\217\132 \217\136\
        \\217\129\217\130",
       "\216\170\216\170\217\138\216\173 \217\133\216\185\216\167\217\132\216\172\216\169 \216\167\
        \\217\132\217\132\216\186\216\169 \216\167\217\132\216\183\216\168\217\138\216\185\
        \\217\138\216\169 \217\132\216\163\216\172\217\135\216\178\216\169 \216\167\217\132\
        \\216\173\216\167\216\179\217\136\216\168 \216\170\216\173\217\132\217\138\217\132 \
        \\217\136\217\129\217\135\217\133 \216\167\217\132\217\134\216\181\217\136\216\181 \
        \\216\167\217\132\217\133\217\131\216\170\217\136\216\168\216\169 \216\168\216\167\
        \\217\132\217\132\216\186\216\169 \216\167\217\132\216\185\216\177\216\168\217\138\
        \\216\169 \216\168\216\175\217\130\216\169 \216\185\216\167\217\132\217\138\216\169. \
        \\216\170\216\179\216\170\216\174\216\175\217\133 \216\167\217\132\216\163\217\134\
        \\216\184\217\133\216\169 \216\167\217\132\216\173\216\175\217\138\216\171\216\169 \
        \\216\167\217\132\216\163\216\179\216\167\217\132\217\138\216\168 \216\167\217\132\
        \\216\165\216\173\216\181\216\167\216\166\217\138\216\169 \217\132\217\132\216\170\
        \\216\185\216\177\217\129 \216\185\217\132\217\137 \216\167\217\132\217\131\217\132\
        \\217\133\216\167\216\170 \217\136\216\167\217\132\216\172\217\133\217\132.",
       "\216\169\216\163\216\165\216\162\217\137\216\166\216\164"),
      ("fa", "fas", "Arab",
       "\217\136 \216\175\216\177 \216\168\217\135 \216\167\216\178 \218\169\217\135 \216\168\216\167 \
        \\216\168\216\177\216\167\219\140 \216\170\216\167 \216\168\216\177 \217\190\216\179 \
        \\217\190\219\140\216\180 \216\178\219\140\216\177 \216\177\217\136\219\140 \217\133\
        \\219\140\216\167\217\134 \216\168\219\140\217\134 \218\134\217\136\217\134 \216\167\
        \\218\175\216\177 \216\167\217\133\216\167 \217\136\217\132\219\140 \219\140\216\167 \
        \\217\135\217\133 \217\134\219\140\216\178 \217\129\217\130\216\183 \216\170\217\134\
        \\217\135\216\167 \216\174\219\140\217\132\219\140 \216\168\216\179\219\140\216\167\
        \\216\177 \218\169\217\133 \216\178\219\140\216\167\216\175 \217\135\217\133\217\135 \
        \\217\135\216\177 \217\135\219\140\218\134 \218\134\217\134\216\175 \218\134\217\135 \
        \\218\169\219\140 \218\169\216\172\216\167 \218\134\216\177\216\167 \217\133\217\134 \
        \\216\170\217\136 \216\167\217\136 \217\133\216\167 \216\180\217\133\216\167 \216\162\
        \\217\134\217\135\216\167 \216\174\217\136\216\175 \216\167\219\140\217\134 \216\162\
        \\217\134 \216\167\216\179\216\170 \216\168\217\136\216\175 \216\180\216\175 \216\180\
        \\217\136\216\175 \217\133\219\140 \217\135\216\179\216\170 \217\134\219\140\216\179\
        \\216\170 \216\168\216\167\219\140\216\175 \216\180\216\167\219\140\216\175 \218\169\
        \\216\170\216\167\216\168 \216\180\217\135\216\177 \216\178\216\168\216\167\217\134 \
        \\217\129\216\167\216\177\216\179\219\140",
       "\217\190\216\177\216\175\216\167\216\178\216\180 \216\178\216\168\216\167\217\134 \216\183\
        \\216\168\219\140\216\185\219\140 \216\168\217\135 \216\177\216\167\219\140\216\167\
        \\217\134\217\135\226\128\140\217\135\216\167 \216\167\217\133\218\169\216\167\217\134 \
        \\217\133\219\140\226\128\140\216\175\217\135\216\175 \217\133\216\170\217\136\217\134 \
        \\217\134\217\136\216\180\216\170\217\135\226\128\140\216\180\216\175\217\135 \216\168\
        \\217\135 \216\178\216\168\216\167\217\134 \217\129\216\167\216\177\216\179\219\140 \
        \\216\177\216\167 \216\168\216\167 \216\175\217\130\216\170 \216\168\216\167\217\132\
        \\216\167 \216\170\216\173\217\132\219\140\217\132 \217\136 \216\175\216\177\218\169 \
        \\218\169\217\134\217\134\216\175. \216\168\216\179\219\140\216\167\216\177\219\140 \
        \\216\167\216\178 \216\179\216\167\217\133\216\167\217\134\217\135\226\128\140\217\135\
        \\216\167 \216\168\216\177\216\167\219\140 \216\180\217\134\216\167\216\179\216\167\
        \\219\140\219\140 \217\136\216\167\218\152\217\135\226\128\140\217\135\216\167 \217\136\
        \ \216\172\217\133\217\132\217\135\226\128\140\217\135\216\167 \216\167\216\178 \
        \\216\177\217\136\216\180\226\128\140\217\135\216\167\219\140 \216\162\217\133\216\167\
        \\216\177\219\140 \216\167\216\179\216\170\217\129\216\167\216\175\217\135 \217\133\
        \\219\140\226\128\140\218\169\217\134\217\134\216\175.",
       "\217\190\218\134\218\152\218\175\219\140\218\169"),
      ("ur", "urd", "Arab",
       "\216\167\217\136\216\177 \218\169\216\167 \218\169\219\140 \218\169\219\146 \218\169\217\136 \
        \\216\179\219\146 \217\133\219\140\218\186 \217\190\216\177 \216\170\218\169 \217\132\
        \\219\140\219\146 \216\179\216\167\216\170\218\190 \217\134\219\146 \219\129\219\146 \
        \\219\129\219\140\218\186 \216\170\218\190\216\167 \216\170\218\190\219\140 \216\170\
        \\218\190\219\146 \219\129\217\136 \219\129\217\136\218\186 \218\175\216\167 \218\175\
        \\219\140 \218\175\219\146 \217\134\219\129\219\140\218\186 \216\172\219\140 \219\129\
        \\216\167\218\186 \217\133\218\175\216\177 \217\132\219\140\218\169\217\134 \219\140\
        \\216\167 \218\169\219\140\217\136\217\134\218\169\219\129 \216\167\218\175\216\177 \
        \\216\172\216\168 \216\172\219\129\216\167\218\186 \218\169\219\140\216\179\219\146 \
        \\218\169\219\140\216\167 \218\169\217\136\217\134 \218\169\219\140\217\136\218\186 \
        \\219\140\219\129 \217\136\219\129 \216\167\216\179 \216\167\217\134 \216\170\217\133 \
        \\216\162\217\190 \219\129\217\133 \216\168\219\129\216\170 \218\169\217\133 \216\167\
        \\218\134\218\190\216\167 \216\168\216\177\216\167 \217\134\219\140\216\167 \217\190\
        \\216\177\216\167\217\134\216\167 \216\168\218\145\216\167 \218\134\218\190\217\136\
        \\217\185\216\167 \216\167\216\177\216\175\217\136 \216\178\216\168\216\167\217\134 \
        \\216\180\219\129\216\177 \216\162\216\175\217\133\219\140 \218\169\216\170\216\167\
        \\216\168 \217\136\217\130\216\170 \216\175\217\134",
       "\217\130\216\175\216\177\216\170\219\140 \216\178\216\168\216\167\217\134 \218\169\219\140 \
        \\217\190\216\177\217\136\216\179\219\140\216\179\217\134\218\175 \218\169\217\133\
        \\217\190\219\140\217\136\217\185\216\177 \218\169\217\136 \216\167\216\177\216\175\
        \\217\136 \216\178\216\168\216\167\217\134 \217\133\219\140\218\186 \217\132\218\169\
        \\218\190\219\140 \218\175\216\166\219\140 \216\170\216\173\216\177\219\140\216\177\
        \\217\136\218\186 \218\169\216\167 \216\175\216\177\216\179\216\170 \216\170\216\172\
        \\216\178\219\140\219\129 \218\169\216\177\217\134\219\146 \216\167\217\136\216\177 \
        \\216\167\217\134\219\129\219\140\218\186 \216\179\217\133\216\172\218\190\217\134\
        \\219\146 \218\169\219\146 \217\130\216\167\216\168\217\132 \216\168\217\134\216\167\
        \\216\170\219\140 \219\129\219\146\219\148 \216\172\216\175\219\140\216\175 \217\134\
        \\216\184\216\167\217\133 \216\167\217\132\217\129\216\167\216\184 \216\167\217\136\
        \\216\177 \216\172\217\133\217\132\217\136\218\186 \218\169\219\140 \216\180\217\134\
        \\216\167\216\174\216\170 \218\169\219\146 \217\132\219\140\219\146 \216\180\217\133\
        \\216\167\216\177\219\140\216\167\216\170\219\140 \216\183\216\177\219\140\217\130\
        \\219\146 \216\167\216\179\216\170\216\185\217\133\216\167\217\132 \218\169\216\177\
        \\216\170\219\146 \219\129\219\140\218\186\219\148",
       "\217\185\218\136\218\145\218\186\219\146\218\190\219\129"),
      ("ps", "pus", "Arab",
       "\216\167\217\136 \217\190\217\135 \216\175 \216\170\217\135 \217\132\217\135 \216\179\216\177\
        \\217\135 \217\132\217\190\216\167\216\177\217\135 \217\190\216\177 \216\170\216\177 \
        \\218\169\219\144 \218\134\219\144 \216\175\216\167 \216\175\216\186\217\135 \217\135\
        \\216\186\217\135 \219\140\217\136 \219\140\217\136\217\135 \216\175\217\136\217\135 \
        \\216\175\219\140 \216\175\217\135 \216\175\217\138 \217\136\217\136 \217\136\217\135 \
        \\217\136\217\138 \216\168\217\135 \217\134\217\135 \217\135\217\136 \216\174\217\136 \
        \\219\140\216\167 \218\129\218\169\217\135 \218\169\217\135 \218\169\217\132\217\135 \
        \\218\134\219\140\216\177\216\170\217\135 \218\133\217\134\218\171\217\135 \218\133\
        \\217\135 \218\133\217\136\218\169 \217\136\217\132\219\144 \216\178\217\135 \217\133\
        \\217\136\218\150 \216\170\216\167\216\179\217\136 \216\175\217\136\219\140 \218\137\
        \\219\140\216\177 \217\132\218\150 \218\154\217\135 \216\168\216\175 \217\134\217\136\
        \\219\140 \216\178\217\136\218\147 \217\190\218\154\216\170\217\136 \218\152\216\168\
        \\217\135 \218\154\216\167\216\177 \216\179\218\147\219\140 \218\169\216\170\216\167\
        \\216\168 \217\136\216\174\216\170 \217\136\216\177\218\129 \218\169\216\167\217\132",
       "\216\175 \216\183\216\168\219\140\216\185\217\138 \218\152\216\168\219\144 \217\190\216\177\
        \\217\136\216\179\216\179 \218\169\217\136\217\132 \218\169\217\133\217\190\219\140\
        \\217\136\217\188\216\177 \216\170\217\135 \216\175\216\167 \217\136\218\147\216\170\
        \\219\140\216\167 \217\136\216\177\218\169\217\136\217\138 \218\134\219\144 \217\190\
        \\217\135 \217\190\218\154\216\170\217\136 \218\152\216\168\217\135 \217\132\219\140\
        \\218\169\217\132 \216\180\217\136\217\138 \217\133\216\170\217\134\217\136\217\134\
        \\217\135 \216\170\216\173\217\132\219\140\217\132 \216\167\217\136 \217\136\217\190\
        \\219\144\218\152\217\134\217\138. \216\185\216\181\216\177\217\138 \216\179\219\140\
        \\216\179\217\188\217\133\217\136\217\134\217\135 \216\175 \218\169\217\132\217\133\
        \\217\136 \216\167\217\136 \216\172\217\133\217\132\217\136 \216\175 \217\190\219\140\
        \\218\152\217\134\216\175\217\132\217\136 \217\132\217\190\216\167\216\177\217\135 \
        \\216\167\216\173\216\181\216\167\219\140\217\136\217\138 \216\183\216\177\219\140\
        \\217\130\219\144 \218\169\216\167\216\177\217\136\217\138.",
       "\217\188\218\137\218\147\218\188\218\154\218\129\218\133\218\150\218\171\219\144\219\141"),
      ("he", "heb", "Hebr",
       "\215\144\215\170 \215\169\215\156 \215\162\215\156 \215\144\215\156 \215\150\215\148 \215\162\
        \\215\157 \215\144\215\149 \215\149\215\146\215\157 \215\158\215\153 \215\144\215\157 \
        \\215\144\215\145\215\156 \215\144\215\154 \215\168\215\167 \215\162\215\149\215\147 \
        \\215\155\215\145\215\168 \215\156\215\144 \215\158\215\148 \215\144\215\153\215\154 \
        \\215\153\215\169 \215\148\215\153\215\148 \215\148\215\153\215\170\215\148 \215\148\
        \\215\153\215\149 \215\153\215\148\215\153\215\148 \215\156\215\148\215\153\215\149\
        \\215\170 \215\144\215\160\215\153 \215\144\215\170\215\148 \215\148\215\149\215\144 \
        \\215\148\215\153\215\144 \215\144\215\160\215\151\215\160\215\149 \215\144\215\170\
        \\215\157 \215\148\215\157 \215\148\215\150\215\149 \215\156\215\153 \215\156\215\154 \
        \\215\156\215\149 \215\156\215\148 \215\156\215\160\215\149 \215\156\215\155\215\157 \
        \\215\156\215\148\215\157 \215\169\215\156\215\153 \215\169\215\156\215\154 \215\169\
        \\215\156\215\149 \215\169\215\156\215\148 \215\169\215\156\215\160\215\149 \215\150\
        \\215\148\215\149 \215\150\215\144\215\170 \215\144\215\156\215\148 \215\155\215\156 \
        \\215\155\215\158\215\148 \215\148\215\168\215\145\215\148 \215\158\215\162\215\152 \
        \\215\152\215\149\215\145 \215\151\215\147\215\169 \215\146\215\147\215\149\215\156 \
        \\215\167\215\152\215\159 \215\162\215\145\215\168\215\153\215\170",
       "\215\162\215\153\215\145\215\149\215\147 \215\169\215\164\215\148 \215\152\215\145\215\162\
        \\215\153\215\170 \215\158\215\144\215\164\215\169\215\168 \215\156\215\158\215\151\
        \\215\169\215\145\215\153\215\157 \215\156\215\160\215\170\215\151 \215\149\215\156\
        \\215\148\215\145\215\153\215\159 \215\152\215\167\215\161\215\152\215\153\215\157 \
        \\215\148\215\155\215\170\215\149\215\145\215\153\215\157 \215\145\215\162\215\145\
        \\215\168\215\153\215\170 \215\145\215\168\215\158\215\170 \215\147\215\153\215\149\
        \\215\167 \215\146\215\145\215\149\215\148\215\148. \215\158\215\162\215\168\215\155\
        \\215\149\215\170 \215\158\215\149\215\147\215\168\215\160\215\153\215\149\215\170 \
        \\215\158\215\169\215\170\215\158\215\169\215\149\215\170 \215\145\215\169\215\153\
        \\215\152\215\149\215\170 \215\161\215\152\215\152\215\153\215\161\215\152\215\153\
        \\215\149\215\170 \215\155\215\147\215\153 \215\156\215\150\215\148\215\149\215\170 \
        \\215\158\215\153\215\156\215\153\215\157 \215\149\215\158\215\169\215\164\215\152\
        \\215\153\215\157.",
       "\215\154\215\157\215\159\215\163\215\165"),
      ("yi", "yid", "Hebr",
       "\215\147\215\162\215\168 \215\147\215\153 \215\147\215\144\214\184\215\161 \215\144\214\183 \
        \\215\144\214\183\215\159 \215\144\215\149\215\159 \215\144\215\153\215\159 \215\144\
        \\215\149\215\153\215\163 \215\166\215\149 \215\164\214\191\215\149\215\159 \215\158\
        \\215\153\215\152 \215\164\214\191\215\144\214\183\215\168 \215\149\215\149\215\162\
        \\215\146\215\159 \215\145\215\153\215\150 \215\160\215\144\214\184\215\154 \215\144\
        \\214\183\215\150 \215\149\215\149\215\162\215\159 \215\149\215\149\215\149\214\188 \
        \\215\149\215\149\215\153 \215\149\215\149\215\144\214\184\215\161 \215\149\215\149\
        \\215\162\215\168 \215\144\215\153\215\150 \215\150\215\162\215\160\215\162\215\159 \
        \\215\150\215\178\214\183\215\160\215\162\215\159 \215\146\215\162\215\149\215\149\
        \\215\162\215\159 \215\149\215\149\215\162\215\152 \215\148\215\144\214\184\215\152 \
        \\215\148\215\144\214\184\215\145\215\159 \215\167\215\162\215\159 \215\147\215\144\
        \\214\183\215\168\215\163 \215\160\215\153\215\169\215\152 \215\160\215\153\215\152 \
        \\215\153\215\144\214\184 \215\144\214\184\215\145\215\162\215\168 \215\144\214\184\
        \\215\147\215\162\215\168 \215\149\215\149\215\178\214\183\215\156 \215\144\215\149\
        \\215\153\215\145 \215\144\215\153\215\154 \215\147\215\149 \215\162\215\168 \215\150\
        \\215\153 \215\162\215\161 \215\158\215\153\215\168 \215\144\215\153\215\168 \215\150\
        \\215\153\215\153 \215\150\215\178\214\183\215\159 \215\153\215\153\214\180\215\147\
        \\215\153\215\169 \215\169\215\164\214\188\215\168\215\144\214\183\215\154 \215\169\
        \\215\152\215\144\214\184\215\152 \215\158\215\162\215\160\215\152\215\169 \215\145\
        \\215\149\215\154 \215\166\215\178\214\183\215\152 \215\152\215\144\214\184\215\146 \
        \\215\150\215\153\215\153\215\162\215\168 \215\146\215\149\215\152",
       "\215\160\215\144\214\183\215\152\215\153\215\168\215\156\215\162\215\155\215\162 \215\169\
        \\215\164\214\188\215\168\215\144\214\183\215\154 \215\145\215\144\214\183\215\144\
        \\214\183\215\168\215\145\215\162\215\152\215\149\215\160\215\146 \215\147\215\162\
        \\215\168\215\158\215\162\215\146\215\156\215\162\215\155\215\152 \215\167\215\144\
        \\214\184\215\158\215\164\214\188\215\153\215\149\215\152\215\162\215\168\215\161 \
        \\215\166\215\149 \215\144\214\183\215\160\215\144\214\183\215\156\215\153\215\150\
        \\215\153\215\168\215\159 \215\152\215\162\215\167\215\161\215\152\215\159 \215\146\
        \\215\162\215\169\215\168\215\153\215\145\215\159 \215\144\215\149\215\153\215\163 \
        \\215\153\215\153\214\180\215\147\215\153\215\169 \215\158\215\153\215\152 \215\146\
        \\215\168\215\149\215\153\215\161 \215\164\214\188\215\153\215\160\215\167\215\152\
        \\215\156\215\162\215\155\215\167\215\153\215\153\215\152. \215\158\215\144\214\184\
        \\215\147\215\162\215\168\215\160\215\162 \215\161\215\153\215\161\215\152\215\162\
        \\215\158\215\162\215\159 \215\160\215\153\215\166\215\159 \215\161\215\152\215\144\
        \\214\183\215\152\215\153\215\161\215\152\215\153\215\169\215\162 \215\158\215\162\
        \\215\152\215\144\214\184\215\147\215\159 \215\166\215\149 \215\147\215\162\215\168\
        \\215\167\215\162\215\160\215\162\215\159 \215\149\215\149\215\162\215\168\215\152\
        \\215\162\215\168 \215\144\215\149\215\159 \215\150\215\144\214\183\215\166\215\159.",
       "\215\178\215\177\215\176"),
      ("hi", "hin", "Deva",
       "\224\164\148\224\164\176 \224\164\149\224\164\190 \224\164\149\224\165\128 \224\164\149\
        \\224\165\135 \224\164\149\224\165\139 \224\164\184\224\165\135 \224\164\174\
        \\224\165\135\224\164\130 \224\164\170\224\164\176 \224\164\164\224\164\149 \
        \\224\164\178\224\164\191\224\164\143 \224\164\184\224\164\190\224\164\165 \224\164\168\
        \\224\165\135 \224\164\185\224\165\136 \224\164\185\224\165\136\224\164\130 \
        \\224\164\165\224\164\190 \224\164\165\224\165\128 \224\164\165\224\165\135 \
        \\224\164\185\224\165\139 \224\164\185\224\165\130\224\164\129 \224\164\185\224\165\139\
        \\224\164\151\224\164\190 \224\164\185\224\165\139\224\164\151\224\165\128 \224\164\185\
        \\224\165\139\224\164\130\224\164\151\224\165\135 \224\164\168\224\164\185\224\165\128\
        \\224\164\130 \224\164\156\224\165\128 \224\164\185\224\164\190\224\164\129 \
        \\224\164\178\224\165\135\224\164\149\224\164\191\224\164\168 \224\164\174\224\164\151\
        \\224\164\176 \224\164\175\224\164\190 \224\164\149\224\165\141\224\164\175\224\165\139\
        \\224\164\130\224\164\149\224\164\191 \224\164\133\224\164\151\224\164\176 \224\164\156\
        \\224\164\172 \224\164\156\224\164\185\224\164\190\224\164\129 \224\164\149\224\165\136\
        \\224\164\184\224\165\135 \224\164\149\224\165\141\224\164\175\224\164\190 \224\164\149\
        \\224\165\140\224\164\168 \224\164\149\224\165\141\224\164\175\224\165\139\224\164\130 \
        \\224\164\175\224\164\185 \224\164\181\224\164\185 \224\164\135\224\164\184 \
        \\224\164\137\224\164\184 \224\164\185\224\164\174 \224\164\164\224\165\129\224\164\174\
        \ \224\164\134\224\164\170 \224\164\174\224\165\136\224\164\130 \224\164\172\
        \\224\164\185\224\165\129\224\164\164 \224\164\149\224\164\174 \224\164\133\224\164\154\
        \\224\165\141\224\164\155\224\164\190 \224\164\172\224\165\129\224\164\176\224\164\190 \
        \\224\164\168\224\164\175\224\164\190 \224\164\170\224\165\129\224\164\176\224\164\190\
        \\224\164\168\224\164\190 \224\164\172\224\164\161\224\164\188\224\164\190 \224\164\155\
        \\224\165\139\224\164\159\224\164\190 \224\164\185\224\164\191\224\164\130\224\164\166\
        \\224\165\128 \224\164\173\224\164\190\224\164\183\224\164\190 \224\164\182\224\164\185\
        \\224\164\176 \224\164\134\224\164\166\224\164\174\224\165\128 \224\164\149\224\164\191\
        \\224\164\164\224\164\190\224\164\172 \224\164\184\224\164\174\224\164\175 \224\164\166\
        \\224\164\191\224\164\168",
       "\224\164\170\224\165\141\224\164\176\224\164\190\224\164\149\224\165\131\224\164\164\
        \\224\164\191\224\164\149 \224\164\173\224\164\190\224\164\183\224\164\190 \224\164\170\
        \\224\165\141\224\164\176\224\164\184\224\164\130\224\164\184\224\165\141\224\164\149\
        \\224\164\176\224\164\163 \224\164\149\224\164\130\224\164\170\224\165\141\224\164\175\
        \\224\165\130\224\164\159\224\164\176 \224\164\149\224\165\139 \224\164\185\224\164\191\
        \\224\164\130\224\164\166\224\165\128 \224\164\173\224\164\190\224\164\183\224\164\190 \
        \\224\164\174\224\165\135\224\164\130 \224\164\178\224\164\191\224\164\150\224\165\135 \
        \\224\164\151\224\164\143 \224\164\170\224\164\190\224\164\160 \224\164\149\224\164\190\
        \ \224\164\184\224\164\159\224\165\128\224\164\149 \224\164\181\224\164\191\224\164\182\
        \\224\165\141\224\164\178\224\165\135\224\164\183\224\164\163 \224\164\149\224\164\176\
        \\224\164\168\224\165\135 \224\164\148\224\164\176 \224\164\184\224\164\174\224\164\157\
        \\224\164\168\224\165\135 \224\164\174\224\165\135\224\164\130 \224\164\184\224\164\149\
        \\224\165\141\224\164\183\224\164\174 \224\164\172\224\164\168\224\164\190\224\164\164\
        \\224\164\190 \224\164\185\224\165\136\224\165\164 \224\164\149\224\164\136 \
        \\224\164\134\224\164\167\224\165\129\224\164\168\224\164\191\224\164\149 \224\164\170\
        \\224\165\141\224\164\176\224\164\163\224\164\190\224\164\178\224\164\191\224\164\175\
        \\224\164\190\224\164\129 \224\164\182\224\164\172\224\165\141\224\164\166\224\165\139\
        \\224\164\130 \224\164\148\224\164\176 \224\164\181\224\164\190\224\164\149\224\165\141\
        \\224\164\175\224\165\139\224\164\130 \224\164\149\224\165\139 \224\164\170\224\164\185\
        \\224\164\154\224\164\190\224\164\168\224\164\168\224\165\135 \224\164\149\224\165\135 \
        \\224\164\178\224\164\191\224\164\143 \224\164\184\224\164\190\224\164\130\224\164\150\
        \\224\165\141\224\164\175\224\164\191\224\164\149\224\165\128\224\164\175 \224\164\181\
        \\224\164\191\224\164\167\224\164\191\224\164\175\224\165\139\224\164\130 \224\164\149\
        \\224\164\190 \224\164\137\224\164\170\224\164\175\224\165\139\224\164\151 \224\164\149\
        \\224\164\176\224\164\164\224\165\128 \224\164\185\224\165\136\224\164\130\224\165\164",
       ""),
      ("mr", "mar", "Deva",
       "\224\164\134\224\164\163\224\164\191 \224\164\149\224\164\191\224\164\130\224\164\181\
        \\224\164\190 \224\164\170\224\164\163 \224\164\170\224\164\176\224\164\130\224\164\164\
        \\224\165\129 \224\164\149\224\164\190\224\164\176\224\164\163 \224\164\156\224\164\176\
        \ \224\164\164\224\164\176 \224\164\149\224\165\128 \224\164\185\224\165\135 \
        \\224\164\185\224\164\190 \224\164\185\224\165\128 \224\164\164\224\165\139 \
        \\224\164\164\224\165\128 \224\164\164\224\165\135 \224\164\143\224\164\149 \
        \\224\164\166\224\165\139\224\164\168 \224\164\164\224\165\128\224\164\168 \224\164\134\
        \\224\164\185\224\165\135 \224\164\134\224\164\185\224\165\135\224\164\164 \224\164\185\
        \\224\165\139\224\164\164\224\164\190 \224\164\185\224\165\139\224\164\164\224\165\128 \
        \\224\164\185\224\165\139\224\164\164\224\165\135 \224\164\168\224\164\190\224\164\185\
        \\224\165\128 \224\164\168\224\164\190\224\164\185\224\165\128\224\164\164 \224\164\185\
        \\224\165\139\224\164\175 \224\164\174\224\165\128 \224\164\164\224\165\130 \
        \\224\164\164\224\165\129\224\164\174\224\165\141\224\164\185\224\165\128 \224\164\134\
        \\224\164\174\224\165\141\224\164\185\224\165\128 \224\164\164\224\165\135 \224\164\164\
        \\224\165\141\224\164\175\224\164\190 \224\164\174\224\164\190\224\164\157\224\165\135 \
        \\224\164\164\224\165\129\224\164\174\224\164\154\224\165\135 \224\164\134\224\164\174\
        \\224\164\154\224\165\135 \224\164\164\224\165\141\224\164\175\224\164\190\224\164\130\
        \\224\164\154\224\165\135 \224\164\174\224\164\167\224\165\141\224\164\175\224\165\135 \
        \\224\164\181\224\164\176 \224\164\150\224\164\190\224\164\178\224\165\128 \224\164\170\
        \\224\164\190\224\164\184\224\165\130\224\164\168 \224\164\170\224\164\176\224\165\141\
        \\224\164\175\224\164\130\224\164\164 \224\164\184\224\164\190\224\164\160\224\165\128 \
        \\224\164\184\224\165\139\224\164\172\224\164\164 \224\164\175\224\165\135\224\164\165\
        \\224\165\135 \224\164\164\224\165\135\224\164\165\224\165\135 \224\164\149\224\164\184\
        \\224\165\135 \224\164\149\224\164\190\224\164\175 \224\164\149\224\165\139\224\164\163\
        \ \224\164\149\224\165\129\224\164\160\224\165\135 \224\164\149\224\165\135\224\164\181\
        \\224\165\141\224\164\185\224\164\190 \224\164\149\224\164\190 \224\164\150\224\165\130\
        \\224\164\170 \224\164\149\224\164\174\224\165\128 \224\164\154\224\164\190\224\164\130\
        \\224\164\151\224\164\178\224\165\135 \224\164\174\224\165\139\224\164\160\224\165\135 \
        \\224\164\178\224\164\185\224\164\190\224\164\168 \224\164\168\224\164\181\224\165\128\
        \\224\164\168 \224\164\156\224\165\129\224\164\168\224\165\135 \224\164\174\224\164\176\
        \\224\164\190\224\164\160\224\165\128 \224\164\173\224\164\190\224\164\183\224\164\190 \
        \\224\164\182\224\164\185\224\164\176 \224\164\174\224\164\190\224\164\163\224\165\130\
        \\224\164\184 \224\164\170\224\165\129\224\164\184\224\165\141\224\164\164\224\164\149 \
        \\224\164\181\224\165\135\224\164\179 \224\164\166\224\164\191\224\164\181\224\164\184 \
        \\224\164\157\224\164\190\224\164\178\224\165\135 \224\164\149\224\164\176\224\164\164",
       "\224\164\168\224\165\136\224\164\184\224\164\176\224\165\141\224\164\151\224\164\191\
        \\224\164\149 \224\164\173\224\164\190\224\164\183\224\164\190 \224\164\170\224\165\141\
        \\224\164\176\224\164\149\224\165\141\224\164\176\224\164\191\224\164\175\224\164\190 \
        \\224\164\184\224\164\130\224\164\151\224\164\163\224\164\149\224\164\190\224\164\178\
        \\224\164\190 \224\164\174\224\164\176\224\164\190\224\164\160\224\165\128 \224\164\173\
        \\224\164\190\224\164\183\224\165\135\224\164\164 \224\164\178\224\164\191\224\164\185\
        \\224\164\191\224\164\178\224\165\135\224\164\178\224\164\190 \224\164\174\224\164\156\
        \\224\164\149\224\165\130\224\164\176 \224\164\133\224\164\154\224\165\130\224\164\149\
        \\224\164\170\224\164\163\224\165\135 \224\164\181\224\164\191\224\164\182\224\165\141\
        \\224\164\178\224\165\135\224\164\183\224\164\191\224\164\164 \224\164\149\224\164\176\
        \\224\164\163\224\165\141\224\164\175\224\164\190\224\164\184 \224\164\134\224\164\163\
        \\224\164\191 \224\164\184\224\164\174\224\164\156\224\165\130\224\164\168 \224\164\152\
        \\224\165\135\224\164\163\224\165\141\224\164\175\224\164\190\224\164\184 \224\164\174\
        \\224\164\166\224\164\164 \224\164\149\224\164\176\224\164\164\224\165\135. \
        \\224\164\134\224\164\167\224\165\129\224\164\168\224\164\191\224\164\149 \224\164\170\
        \\224\165\141\224\164\176\224\164\163\224\164\190\224\164\178\224\165\128 \224\164\182\
        \\224\164\172\224\165\141\224\164\166 \224\164\134\224\164\163\224\164\191 \224\164\181\
        \\224\164\190\224\164\149\224\165\141\224\164\175\224\165\135 \224\164\147\224\164\179\
        \\224\164\150\224\164\163\224\165\141\224\164\175\224\164\190\224\164\184\224\164\190\
        \\224\164\160\224\165\128 \224\164\184\224\164\190\224\164\130\224\164\150\224\165\141\
        \\224\164\175\224\164\191\224\164\149\224\165\128\224\164\175 \224\164\170\224\164\166\
        \\224\165\141\224\164\167\224\164\164\224\165\128 \224\164\181\224\164\190\224\164\170\
        \\224\164\176\224\164\164\224\164\190\224\164\164.",
       "\224\164\179"),
      ("ne", "nep", "Deva",
       "\224\164\176 \224\164\181\224\164\190 \224\164\164\224\164\176 \224\164\149\224\164\191\
        \\224\164\168\224\164\149\224\164\191 \224\164\175\224\164\166\224\164\191 \224\164\173\
        \\224\164\168\224\165\135 \224\164\149\224\164\191 \224\164\175\224\165\139 \
        \\224\164\164\224\165\141\224\164\175\224\165\139 \224\164\175\224\165\128 \224\164\164\
        \\224\165\128 \224\164\143\224\164\149 \224\164\166\224\165\129\224\164\136 \
        \\224\164\164\224\165\128\224\164\168 \224\164\155 \224\164\155\224\164\168\224\165\141\
        \ \224\164\155\224\165\129 \224\164\155\224\165\140\224\164\130 \224\164\165\
        \\224\164\191\224\164\175\224\165\139 \224\164\165\224\164\191\224\164\143 \224\164\185\
        \\224\165\129\224\164\168\224\165\141 \224\164\185\224\165\139 \224\164\185\224\165\139\
        \\224\164\135\224\164\168 \224\164\155\224\165\136\224\164\168 \224\164\155\224\165\136\
        \\224\164\168\224\164\168\224\165\141 \224\164\174 \224\164\164\224\164\129 \
        \\224\164\164\224\164\191\224\164\174\224\165\128 \224\164\164\224\164\170\224\164\190\
        \\224\164\136\224\164\130 \224\164\185\224\164\190\224\164\174\224\165\128 \224\164\137\
        \\224\164\168\224\165\128 \224\164\137\224\164\168\224\165\128\224\164\185\224\164\176\
        \\224\165\130 \224\164\174\224\165\135\224\164\176\224\165\139 \224\164\164\224\164\191\
        \\224\164\174\224\165\141\224\164\176\224\165\139 \224\164\185\224\164\190\224\164\174\
        \\224\165\141\224\164\176\224\165\139 \224\164\149\224\165\139 \224\164\149\224\164\190\
        \ \224\164\149\224\165\128 \224\164\174\224\164\190 \224\164\172\224\164\190\
        \\224\164\159 \224\164\166\224\165\135\224\164\150\224\164\191 \224\164\184\224\164\174\
        \\224\165\141\224\164\174 \224\164\178\224\164\190\224\164\151\224\164\191 \224\164\184\
        \\224\164\129\224\164\151 \224\164\174\224\164\190\224\164\165\224\164\191 \224\164\164\
        \\224\164\178 \224\164\175\224\164\185\224\164\190\224\164\129 \224\164\164\224\165\141\
        \\224\164\175\224\164\185\224\164\190\224\164\129 \224\164\149\224\164\185\224\164\190\
        \\224\164\129 \224\164\149\224\164\185\224\164\191\224\164\178\224\165\135 \224\164\149\
        \\224\164\184\224\164\176\224\165\128 \224\164\149\224\165\135 \224\164\149\224\165\139\
        \ \224\164\149\224\164\191\224\164\168 \224\164\167\224\165\135\224\164\176\224\165\136\
        \ \224\164\165\224\165\139\224\164\176\224\165\136 \224\164\176\224\164\190\224\164\174\
        \\224\165\141\224\164\176\224\165\139 \224\164\160\224\165\130\224\164\178\224\165\139 \
        \\224\164\184\224\164\190\224\164\168\224\165\139 \224\164\168\224\164\175\224\164\190\
        \\224\164\129 \224\164\170\224\165\129\224\164\176\224\164\190\224\164\168\224\165\139 \
        \\224\164\168\224\165\135\224\164\170\224\164\190\224\164\178\224\165\128 \224\164\173\
        \\224\164\190\224\164\183\224\164\190 \224\164\182\224\164\185\224\164\176 \224\164\174\
        \\224\164\190\224\164\168\224\164\191\224\164\184 \224\164\149\224\164\191\224\164\164\
        \\224\164\190\224\164\172 \224\164\184\224\164\174\224\164\175 \224\164\166\224\164\191\
        \\224\164\168 \224\164\173\224\164\143\224\164\149\224\165\139 \224\164\151\224\164\176\
        \\224\165\141\224\164\168 \224\164\176\224\164\185\224\165\135\224\164\149\224\165\139",
       "\224\164\170\224\165\141\224\164\176\224\164\190\224\164\149\224\165\131\224\164\164\
        \\224\164\191\224\164\149 \224\164\173\224\164\190\224\164\183\224\164\190 \224\164\170\
        \\224\165\141\224\164\176\224\164\182\224\165\139\224\164\167\224\164\168\224\164\178\
        \\224\165\135 \224\164\149\224\164\174\224\165\141\224\164\170\224\165\141\224\164\175\
        \\224\165\129\224\164\159\224\164\176\224\164\178\224\164\190\224\164\136 \224\164\168\
        \\224\165\135\224\164\170\224\164\190\224\164\178\224\165\128 \224\164\173\224\164\190\
        \\224\164\183\224\164\190\224\164\174\224\164\190 \224\164\178\224\165\135\224\164\150\
        \\224\164\191\224\164\143\224\164\149\224\164\190 \224\164\170\224\164\190\224\164\160\
        \\224\164\185\224\164\176\224\165\130 \224\164\184\224\164\185\224\165\128 \224\164\176\
        \\224\165\130\224\164\170\224\164\174\224\164\190 \224\164\181\224\164\191\224\164\182\
        \\224\165\141\224\164\178\224\165\135\224\164\183\224\164\163 \224\164\151\224\164\176\
        \\224\165\141\224\164\168 \224\164\176 \224\164\172\224\165\129\224\164\157\224\165\141\
        \\224\164\168 \224\164\184\224\164\149\224\165\141\224\164\183\224\164\174 \224\164\172\
        \\224\164\168\224\164\190\224\164\137\224\164\129\224\164\155\224\165\164 \224\164\134\
        \\224\164\167\224\165\129\224\164\168\224\164\191\224\164\149 \224\164\170\224\165\141\
        \\224\164\176\224\164\163\224\164\190\224\164\178\224\165\128\224\164\185\224\164\176\
        \\224\165\130\224\164\178\224\165\135 \224\164\182\224\164\172\224\165\141\224\164\166 \
        \\224\164\176 \224\164\181\224\164\190\224\164\149\224\165\141\224\164\175 \224\164\170\
        \\224\164\185\224\164\191\224\164\154\224\164\190\224\164\168 \224\164\151\224\164\176\
        \\224\165\141\224\164\168 \224\164\184\224\164\190\224\164\130\224\164\150\224\165\141\
        \\224\164\175\224\164\191\224\164\149\224\165\128\224\164\175 \224\164\181\224\164\191\
        \\224\164\167\224\164\191 \224\164\170\224\165\141\224\164\176\224\164\175\224\165\139\
        \\224\164\151 \224\164\151\224\164\176\224\165\141\224\164\155\224\164\168\224\165\141\
        \\224\165\164",
       ""),
      ("bn", "ben", "Beng",
       "\224\166\143\224\166\172\224\166\130 \224\166\147 \224\166\172\224\166\190 \224\166\149\
        \\224\166\191\224\166\168\224\167\141\224\166\164\224\167\129 \224\166\149\224\166\190\
        \\224\166\176\224\166\163 \224\166\175\224\166\166\224\166\191 \224\166\164\224\166\172\
        \\224\167\135 \224\166\175\224\167\135 \224\166\143\224\166\135 \224\166\143\
        \\224\166\149\224\166\159\224\166\191 \224\166\166\224\167\129\224\166\135 \224\166\134\
        \\224\166\155\224\167\135 \224\166\155\224\166\191\224\166\178 \224\166\185\224\166\172\
        \\224\167\135 \224\166\168\224\166\190 \224\166\134\224\166\174\224\166\191 \
        \\224\166\164\224\167\129\224\166\174\224\166\191 \224\166\134\224\166\170\224\166\168\
        \\224\166\191 \224\166\184\224\167\135 \224\166\164\224\166\190\224\166\176\224\166\190\
        \ \224\166\134\224\166\174\224\166\176\224\166\190 \224\166\134\224\166\174\224\166\190\
        \\224\166\176 \224\166\174\224\166\167\224\167\141\224\166\175\224\167\135 \224\166\165\
        \\224\167\135\224\166\149\224\167\135 \224\166\156\224\166\168\224\167\141\224\166\175 \
        \\224\166\184\224\166\190\224\166\165\224\167\135 \224\166\143\224\166\150\224\166\190\
        \\224\166\168\224\167\135 \224\166\149\224\167\139\224\166\165\224\166\190\224\166\175\
        \\224\166\188 \224\166\149\224\167\128\224\166\173\224\166\190\224\166\172\224\167\135 \
        \\224\166\149\224\167\128 \224\166\149\224\167\135 \224\166\149\224\167\135\224\166\168\
        \ \224\166\133\224\166\168\224\167\135\224\166\149 \224\166\173\224\166\190\224\166\178\
        \\224\167\139 \224\166\172\224\166\161\224\166\188 \224\166\168\224\166\164\224\167\129\
        \\224\166\168 \224\166\172\224\166\190\224\166\130\224\166\178\224\166\190 \224\166\173\
        \\224\166\190\224\166\183\224\166\190 \224\166\172\224\166\135 \224\166\166\224\166\191\
        \\224\166\168",
       "\224\166\170\224\167\141\224\166\176\224\166\190\224\166\149\224\167\131\224\166\164\
        \\224\166\191\224\166\149 \224\166\173\224\166\190\224\166\183\224\166\190 \224\166\170\
        \\224\167\141\224\166\176\224\166\149\224\167\141\224\166\176\224\166\191\224\166\175\
        \\224\166\188\224\166\190\224\166\149\224\166\176\224\166\163 \224\166\149\224\166\174\
        \\224\167\141\224\166\170\224\166\191\224\166\137\224\166\159\224\166\190\224\166\176\
        \\224\166\149\224\167\135 \224\166\172\224\166\190\224\166\130\224\166\178\224\166\190 \
        \\224\166\173\224\166\190\224\166\183\224\166\190\224\166\175\224\166\188 \224\166\178\
        \\224\167\135\224\166\150\224\166\190 \224\166\170\224\166\190\224\166\160\224\167\141\
        \\224\166\175 \224\166\184\224\166\160\224\166\191\224\166\149\224\166\173\224\166\190\
        \\224\166\172\224\167\135 \224\166\172\224\166\191\224\166\182\224\167\141\224\166\178\
        \\224\167\135\224\166\183\224\166\163 \224\166\149\224\166\176\224\166\164\224\167\135 \
        \\224\166\143\224\166\172\224\166\130 \224\166\172\224\167\129\224\166\157\224\166\164\
        \\224\167\135 \224\166\184\224\166\149\224\167\141\224\166\183\224\166\174 \224\166\149\
        \\224\166\176\224\167\135\224\165\164",
       ""),
      ("pa", "pan", "Guru",
       "\224\168\133\224\168\164\224\169\135 \224\168\156\224\168\190\224\168\130 \224\168\170\
        \\224\168\176 \224\168\149\224\168\191\224\168\137\224\168\130\224\168\149\224\168\191 \
        \\224\168\156\224\169\135 \224\168\164\224\168\190\224\168\130 \224\168\149\224\168\191\
        \ \224\168\135\224\168\185 \224\168\137\224\168\185 \224\168\135\224\169\177\
        \\224\168\149 \224\168\166\224\169\139 \224\168\185\224\169\136 \224\168\185\
        \\224\168\168 \224\168\184\224\169\128 \224\168\184\224\168\168 \224\168\168\
        \\224\168\185\224\169\128\224\168\130 \224\168\185\224\168\190\224\168\130 \224\168\174\
        \\224\169\136\224\168\130 \224\168\164\224\169\130\224\169\176 \224\168\164\224\169\129\
        \\224\168\184\224\169\128\224\168\130 \224\168\133\224\168\184\224\169\128\224\168\130 \
        \\224\168\174\224\169\135\224\168\176\224\168\190 \224\168\184\224\168\190\224\168\161\
        \\224\168\190 \224\168\181\224\168\191\224\169\177\224\168\154 \224\168\137\224\169\177\
        \\224\168\164\224\169\135 \224\168\164\224\169\139\224\168\130 \224\168\164\224\169\177\
        \\224\168\149 \224\168\178\224\168\136 \224\168\168\224\168\190\224\168\178 \
        \\224\168\135\224\169\177\224\168\165\224\169\135 \224\168\137\224\169\177\224\168\165\
        \\224\169\135 \224\168\149\224\168\191\224\168\181\224\169\135\224\168\130 \224\168\149\
        \\224\169\128 \224\168\149\224\169\140\224\168\163 \224\168\149\224\168\191\224\169\177\
        \\224\168\165\224\169\135 \224\168\149\224\168\166\224\169\139\224\168\130 \224\168\172\
        \\224\168\185\224\169\129\224\168\164 \224\168\154\224\169\176\224\168\151\224\168\190 \
        \\224\168\181\224\169\177\224\168\161\224\168\190 \224\168\168\224\168\181\224\168\190\
        \\224\168\130 \224\168\170\224\169\176\224\168\156\224\168\190\224\168\172\224\169\128 \
        \\224\168\173\224\168\190\224\168\184\224\168\188\224\168\190 \224\168\149\224\168\191\
        \\224\168\164\224\168\190\224\168\172 \224\168\166\224\168\191\224\168\168",
       "\224\168\149\224\169\129\224\168\166\224\168\176\224\168\164\224\169\128 \224\168\173\
        \\224\168\190\224\168\184\224\168\188\224\168\190 \224\168\170\224\169\141\224\168\176\
        \\224\169\139\224\168\184\224\169\136\224\168\184\224\168\191\224\169\176\224\168\151 \
        \\224\168\149\224\169\176\224\168\170\224\168\191\224\168\138\224\168\159\224\168\176\
        \\224\168\190\224\168\130 \224\168\168\224\169\130\224\169\176 \224\168\170\224\169\176\
        \\224\168\156\224\168\190\224\168\172\224\169\128 \224\168\173\224\168\190\224\168\184\
        \\224\168\188\224\168\190 \224\168\181\224\168\191\224\169\177\224\168\154 \224\168\178\
        \\224\168\191\224\168\150\224\169\135 \224\168\170\224\168\190\224\168\160 \224\168\166\
        \\224\168\190 \224\168\184\224\168\185\224\169\128 \224\168\181\224\168\191\224\168\184\
        \\224\168\188\224\168\178\224\169\135\224\168\184\224\168\188\224\168\163 \224\168\149\
        \\224\168\176\224\168\168 \224\168\133\224\168\164\224\169\135 \224\168\184\224\168\174\
        \\224\168\157\224\168\163 \224\168\166\224\169\135 \224\168\175\224\169\139\224\168\151\
        \ \224\168\172\224\168\163\224\168\190\224\168\137\224\168\130\224\168\166\224\169\128 \
        \\224\168\185\224\169\136\224\165\164",
       ""),
      ("gu", "guj", "Gujr",
       "\224\170\133\224\170\168\224\171\135 \224\170\133\224\170\165\224\170\181\224\170\190 \
        \\224\170\170\224\170\163 \224\170\170\224\170\176\224\170\130\224\170\164\224\171\129 \
        \\224\170\149\224\170\190\224\170\176\224\170\163 \224\170\149\224\171\135 \224\170\156\
        \\224\171\139 \224\170\164\224\171\139 \224\170\134 \224\170\164\224\171\135 \
        \\224\170\143\224\170\149 \224\170\172\224\171\135 \224\170\155\224\171\135 \
        \\224\170\185\224\170\164\224\170\190 \224\170\185\224\170\182\224\171\135 \224\170\168\
        \\224\170\185\224\171\128\224\170\130 \224\170\185\224\170\190 \224\170\185\224\171\129\
        \\224\170\130 \224\170\164\224\171\129\224\170\130 \224\170\164\224\170\174\224\171\135\
        \ \224\170\133\224\170\174\224\171\135 \224\170\174\224\170\190\224\170\176\224\171\129\
        \\224\170\130 \224\170\133\224\170\174\224\170\190\224\170\176\224\171\129\224\170\130 \
        \\224\170\174\224\170\190\224\170\130 \224\170\137\224\170\170\224\170\176 \224\170\165\
        \\224\171\128 \224\170\184\224\171\129\224\170\167\224\171\128 \224\170\174\224\170\190\
        \\224\170\159\224\171\135 \224\170\184\224\170\190\224\170\165\224\171\135 \224\170\133\
        \\224\170\185\224\171\128\224\170\130 \224\170\164\224\171\141\224\170\175\224\170\190\
        \\224\170\130 \224\170\149\224\171\135\224\170\181\224\171\128 \224\170\176\224\171\128\
        \\224\170\164\224\171\135 \224\170\182\224\171\129\224\170\130 \224\170\149\224\171\139\
        \\224\170\163 \224\170\149\224\171\141\224\170\175\224\170\190\224\170\130 \224\170\149\
        \\224\171\141\224\170\175\224\170\190\224\170\176\224\171\135 \224\170\150\224\171\130\
        \\224\170\172 \224\170\184\224\170\190\224\170\176\224\171\129\224\170\130 \224\170\174\
        \\224\171\139\224\170\159\224\171\129\224\170\130 \224\170\168\224\170\181\224\171\129\
        \\224\170\130 \224\170\151\224\171\129\224\170\156\224\170\176\224\170\190\224\170\164\
        \\224\171\128 \224\170\173\224\170\190\224\170\183\224\170\190 \224\170\170\224\171\129\
        \\224\170\184\224\171\141\224\170\164\224\170\149 \224\170\166\224\170\191\224\170\181\
        \\224\170\184",
       "\224\170\149\224\171\129\224\170\166\224\170\176\224\170\164\224\171\128 \224\170\173\
        \\224\170\190\224\170\183\224\170\190 \224\170\170\224\171\141\224\170\176\224\170\149\
        \\224\171\141\224\170\176\224\170\191\224\170\175\224\170\190 \224\170\149\224\170\174\
        \\224\171\141\224\170\170\224\171\141\224\170\175\224\171\129\224\170\159\224\170\176\
        \\224\171\141\224\170\184\224\170\168\224\171\135 \224\170\151\224\171\129\224\170\156\
        \\224\170\176\224\170\190\224\170\164\224\171\128 \224\170\173\224\170\190\224\170\183\
        \\224\170\190\224\170\174\224\170\190\224\170\130 \224\170\178\224\170\150\224\170\190\
        \\224\170\175\224\171\135\224\170\178\224\170\190 \224\170\178\224\170\150\224\170\190\
        \\224\170\163\224\170\168\224\171\129\224\170\130 \224\170\154\224\171\139\224\170\149\
        \\224\171\141\224\170\149\224\170\184 \224\170\181\224\170\191\224\170\182\224\171\141\
        \\224\170\178\224\171\135\224\170\183\224\170\163 \224\170\149\224\170\176\224\170\181\
        \\224\170\190 \224\170\133\224\170\168\224\171\135 \224\170\184\224\170\174\224\170\156\
        \\224\170\181\224\170\190 \224\170\184\224\170\149\224\171\141\224\170\183\224\170\174 \
        \\224\170\172\224\170\168\224\170\190\224\170\181\224\171\135 \224\170\155\224\171\135.",
       ""),
      ("ta", "tam", "Taml",
       "\224\174\174\224\174\177\224\175\141\224\174\177\224\175\129\224\174\174\224\175\141 \
        \\224\174\133\224\174\178\224\175\141\224\174\178\224\174\164\224\175\129 \224\174\134\
        \\224\174\169\224\174\190\224\174\178\224\175\141 \224\174\143\224\174\169\224\175\134\
        \\224\174\169\224\174\191\224\174\178\224\175\141 \224\174\142\224\174\169\224\175\141\
        \\224\174\177\224\174\190\224\174\178\224\175\141 \224\174\133\224\174\164\224\175\129 \
        \\224\174\135\224\174\164\224\175\129 \224\174\146\224\174\169\224\175\141\224\174\177\
        \\224\175\129 \224\174\135\224\174\176\224\174\163\224\175\141\224\174\159\224\175\129 \
        \\224\174\137\224\174\179\224\175\141\224\174\179\224\174\164\224\175\129 \224\174\135\
        \\224\174\176\224\175\129\224\174\168\224\175\141\224\174\164\224\174\164\224\175\129 \
        \\224\174\135\224\174\178\224\175\141\224\174\178\224\175\136 \224\174\134\224\174\174\
        \\224\175\141 \224\174\168\224\174\190\224\174\169\224\175\141 \224\174\168\224\175\128\
        \ \224\174\168\224\175\128\224\174\153\224\175\141\224\174\149\224\174\179\224\175\141 \
        \\224\174\168\224\174\190\224\174\174\224\175\141 \224\174\133\224\174\181\224\174\176\
        \\224\175\141\224\174\149\224\174\179\224\175\141 \224\174\142\224\174\169\224\175\141 \
        \\224\174\168\224\174\174\224\175\141 \224\174\135\224\174\178\224\175\141 \224\174\135\
        \\224\174\176\224\175\129\224\174\168\224\175\141\224\174\164\224\175\129 \224\174\181\
        \\224\174\176\224\175\136 \224\174\149\224\175\141\224\174\149\224\175\129 \224\174\137\
        \\224\174\159\224\174\169\224\175\141 \224\174\135\224\174\153\224\175\141\224\174\149\
        \\224\175\135 \224\174\133\224\174\153\224\175\141\224\174\149\224\175\135 \224\174\142\
        \\224\174\170\224\175\141\224\174\170\224\174\159\224\174\191 \224\174\142\224\174\169\
        \\224\175\141\224\174\169 \224\174\175\224\174\190\224\174\176\224\175\141 \224\174\142\
        \\224\174\153\224\175\141\224\174\149\224\175\135 \224\174\142\224\174\170\224\175\141\
        \\224\174\170\224\175\139\224\174\164\224\175\129 \224\174\174\224\174\191\224\174\149 \
        \\224\174\168\224\174\178\224\175\141\224\174\178 \224\174\170\224\175\134\224\174\176\
        \\224\174\191\224\174\175 \224\174\170\224\175\129\224\174\164\224\174\191\224\174\175 \
        \\224\174\164\224\174\174\224\174\191\224\174\180\224\175\141 \224\174\174\224\175\138\
        \\224\174\180\224\174\191 \224\174\170\224\175\129\224\174\164\224\175\141\224\174\164\
        \\224\174\149\224\174\174\224\175\141 \224\174\168\224\174\190\224\174\179\224\175\141",
       "\224\174\135\224\174\175\224\174\177\224\175\141\224\174\149\224\175\136 \224\174\174\
        \\224\175\138\224\174\180\224\174\191 \224\174\154\224\175\134\224\174\175\224\174\178\
        \\224\174\190\224\174\149\224\175\141\224\174\149\224\174\174\224\175\141 \224\174\149\
        \\224\174\163\224\174\191\224\174\169\224\174\191\224\174\149\224\174\179\224\175\141 \
        \\224\174\164\224\174\174\224\174\191\224\174\180\224\175\141 \224\174\174\224\175\138\
        \\224\174\180\224\174\191\224\174\175\224\174\191\224\174\178\224\175\141 \224\174\142\
        \\224\174\180\224\175\129\224\174\164\224\174\170\224\175\141\224\174\170\224\174\159\
        \\224\175\141\224\174\159 \224\174\137\224\174\176\224\175\136\224\174\149\224\174\179\
        \\224\175\136\224\174\164\224\175\141 \224\174\164\224\175\129\224\174\178\224\175\141\
        \\224\174\178\224\174\191\224\174\175\224\174\174\224\174\190\224\174\149\224\174\170\
        \\224\175\141 \224\174\170\224\174\149\224\175\129\224\174\170\224\175\141\224\174\170\
        \\224\174\190\224\174\175\224\175\141\224\174\181\224\175\129 \224\174\154\224\175\134\
        \\224\174\175\224\175\141\224\174\175\224\174\181\224\175\129\224\174\174\224\175\141 \
        \\224\174\170\224\175\129\224\174\176\224\174\191\224\174\168\224\175\141\224\174\164\
        \\224\175\129\224\174\149\224\175\138\224\174\179\224\175\141\224\174\179\224\174\181\
        \\224\175\129\224\174\174\224\175\141 \224\174\137\224\174\164\224\174\181\224\175\129\
        \\224\174\149\224\174\191\224\174\177\224\174\164\224\175\129.",
       ""),
      ("te", "tel", "Telu",
       "\224\176\174\224\176\176\224\176\191\224\176\175\224\177\129 \224\176\178\224\177\135\
        \\224\176\166\224\176\190 \224\176\149\224\176\190\224\176\168\224\177\128 \224\176\142\
        \\224\176\130\224\176\166\224\177\129\224\176\149\224\176\130\224\176\159\224\177\135 \
        \\224\176\133\224\176\175\224\176\191\224\176\164\224\177\135 \224\176\135\224\176\166\
        \\224\176\191 \224\176\133\224\176\166\224\176\191 \224\176\146\224\176\149\224\176\159\
        \\224\176\191 \224\176\176\224\177\134\224\176\130\224\176\161\224\177\129 \224\176\137\
        \\224\176\130\224\176\166\224\176\191 \224\176\137\224\176\168\224\177\141\224\176\168\
        \\224\176\190\224\176\175\224\176\191 \224\176\149\224\176\190\224\176\166\224\177\129 \
        \\224\176\133\224\176\181\224\177\129\224\176\168\224\177\129 \224\176\168\224\177\135\
        \\224\176\168\224\177\129 \224\176\168\224\177\129\224\176\181\224\177\141\224\176\181\
        \\224\177\129 \224\176\174\224\177\128\224\176\176\224\177\129 \224\176\174\224\177\135\
        \\224\176\174\224\177\129 \224\176\181\224\176\190\224\176\176\224\177\129 \224\176\168\
        \\224\176\190 \224\176\174\224\176\190 \224\176\178\224\177\139 \224\176\170\
        \\224\177\136 \224\176\168\224\177\129\224\176\130\224\176\161\224\176\191 \224\176\181\
        \\224\176\176\224\176\149\224\177\129 \224\176\149\224\177\139\224\176\184\224\176\130 \
        \\224\176\164\224\177\139 \224\176\135\224\176\149\224\177\141\224\176\149\224\176\161 \
        \\224\176\133\224\176\149\224\177\141\224\176\149\224\176\161 \224\176\142\224\176\178\
        \\224\176\190 \224\176\143\224\176\174\224\176\191\224\176\159\224\176\191 \224\176\142\
        \\224\176\181\224\176\176\224\177\129 \224\176\142\224\176\149\224\177\141\224\176\149\
        \\224\176\161 \224\176\142\224\176\170\224\177\141\224\176\170\224\177\129\224\176\161\
        \\224\177\129 \224\176\154\224\176\190\224\176\178\224\176\190 \224\176\174\224\176\130\
        \\224\176\154\224\176\191 \224\176\170\224\177\134\224\176\166\224\177\141\224\176\166 \
        \\224\176\149\224\177\138\224\176\164\224\177\141\224\176\164 \224\176\164\224\177\134\
        \\224\176\178\224\177\129\224\176\151\224\177\129 \224\176\173\224\176\190\224\176\183 \
        \\224\176\170\224\177\129\224\176\184\224\177\141\224\176\164\224\176\149\224\176\130 \
        \\224\176\176\224\177\139\224\176\156\224\177\129",
       "\224\176\184\224\176\185\224\176\156 \224\176\173\224\176\190\224\176\183\224\176\190 \
        \\224\176\170\224\177\141\224\176\176\224\176\190\224\176\184\224\177\134\224\176\184\
        \\224\176\191\224\176\130\224\176\151\224\177\141 \224\176\149\224\176\130\224\176\170\
        \\224\177\141\224\176\175\224\177\130\224\176\159\224\176\176\224\177\141\224\176\178\
        \\224\177\129 \224\176\164\224\177\134\224\176\178\224\177\129\224\176\151\224\177\129 \
        \\224\176\173\224\176\190\224\176\183\224\176\178\224\177\139 \224\176\181\224\177\141\
        \\224\176\176\224\176\190\224\176\184\224\176\191\224\176\168 \224\176\170\224\176\190\
        \\224\176\160\224\177\141\224\176\175\224\176\190\224\176\178\224\176\168\224\177\129 \
        \\224\176\150\224\176\154\224\177\141\224\176\154\224\176\191\224\176\164\224\176\130\
        \\224\176\151\224\176\190 \224\176\181\224\176\191\224\176\182\224\177\141\224\176\178\
        \\224\177\135\224\176\183\224\176\191\224\176\130\224\176\154\224\176\161\224\176\190\
        \\224\176\168\224\176\191\224\176\149\224\176\191 \224\176\174\224\176\176\224\176\191\
        \\224\176\175\224\177\129 \224\176\133\224\176\176\224\177\141\224\176\165\224\176\130 \
        \\224\176\154\224\177\135\224\176\184\224\177\129\224\176\149\224\177\139\224\176\181\
        \\224\176\161\224\176\190\224\176\168\224\176\191\224\176\149\224\176\191 \224\176\184\
        \\224\176\185\224\176\190\224\176\175\224\176\170\224\176\161\224\177\129\224\176\164\
        \\224\177\129\224\176\130\224\176\166\224\176\191.",
       ""),
      ("kn", "kan", "Knda",
       "\224\178\174\224\178\164\224\179\141\224\178\164\224\179\129 \224\178\133\224\178\165\
        \\224\178\181\224\178\190 \224\178\134\224\178\166\224\178\176\224\179\134 \224\178\143\
        \\224\178\149\224\179\134\224\178\130\224\178\166\224\178\176\224\179\134 \224\178\135\
        \\224\178\166\224\179\129 \224\178\133\224\178\166\224\179\129 \224\178\146\224\178\130\
        \\224\178\166\224\179\129 \224\178\142\224\178\176\224\178\161\224\179\129 \224\178\135\
        \\224\178\166\224\179\134 \224\178\135\224\178\181\224\179\134 \224\178\135\224\178\164\
        \\224\179\141\224\178\164\224\179\129 \224\178\133\224\178\178\224\179\141\224\178\178 \
        \\224\178\185\224\179\140\224\178\166\224\179\129 \224\178\168\224\178\190\224\178\168\
        \\224\179\129 \224\178\168\224\179\128\224\178\168\224\179\129 \224\178\168\224\179\128\
        \\224\178\181\224\179\129 \224\178\168\224\178\190\224\178\181\224\179\129 \224\178\133\
        \\224\178\181\224\178\176\224\179\129 \224\178\168\224\178\168\224\179\141\224\178\168 \
        \\224\178\168\224\178\174\224\179\141\224\178\174 \224\178\133\224\178\178\224\179\141\
        \\224\178\178\224\178\191 \224\178\174\224\179\135\224\178\178\224\179\134 \224\178\135\
        \\224\178\130\224\178\166 \224\178\181\224\178\176\224\179\134\224\178\151\224\179\134 \
        \\224\178\151\224\178\190\224\178\151\224\178\191 \224\178\156\224\179\138\224\178\164\
        \\224\179\134 \224\178\135\224\178\178\224\179\141\224\178\178\224\178\191 \224\178\185\
        \\224\179\135\224\178\151\224\179\134 \224\178\143\224\178\168\224\179\129 \224\178\175\
        \\224\178\190\224\178\176\224\179\129 \224\178\142\224\178\178\224\179\141\224\178\178\
        \\224\178\191 \224\178\175\224\178\190\224\178\181\224\178\190\224\178\151 \224\178\164\
        \\224\179\129\224\178\130\224\178\172\224\178\190 \224\178\146\224\178\179\224\179\141\
        \\224\178\179\224\179\134\224\178\175 \224\178\166\224\179\138\224\178\161\224\179\141\
        \\224\178\161 \224\178\185\224\179\138\224\178\184 \224\178\149\224\178\168\224\179\141\
        \\224\178\168\224\178\161 \224\178\173\224\178\190\224\178\183\224\179\134 \224\178\170\
        \\224\179\129\224\178\184\224\179\141\224\178\164\224\178\149 \224\178\166\224\178\191\
        \\224\178\168",
       "\224\178\168\224\179\136\224\178\184\224\178\176\224\179\141\224\178\151\224\178\191\
        \\224\178\149 \224\178\173\224\178\190\224\178\183\224\178\190 \224\178\184\224\178\130\
        \\224\178\184\224\179\141\224\178\149\224\178\176\224\178\163\224\179\134\224\178\175\
        \\224\179\129 \224\178\149\224\178\130\224\178\170\224\179\141\224\178\175\224\179\130\
        \\224\178\159\224\178\176\224\179\141\226\128\140\224\178\151\224\178\179\224\178\191\
        \\224\178\151\224\179\134 \224\178\149\224\178\168\224\179\141\224\178\168\224\178\161 \
        \\224\178\173\224\178\190\224\178\183\224\179\134\224\178\175\224\178\178\224\179\141\
        \\224\178\178\224\178\191 \224\178\172\224\178\176\224\179\134\224\178\166 \224\178\170\
        \\224\178\160\224\179\141\224\178\175\224\178\151\224\178\179\224\178\168\224\179\141\
        \\224\178\168\224\179\129 \224\178\168\224\178\191\224\178\150\224\178\176\224\178\181\
        \\224\178\190\224\178\151\224\178\191 \224\178\181\224\178\191\224\178\182\224\179\141\
        \\224\178\178\224\179\135\224\178\183\224\178\191\224\178\184\224\178\178\224\179\129 \
        \\224\178\174\224\178\164\224\179\141\224\178\164\224\179\129 \224\178\133\224\178\176\
        \\224\179\141\224\178\165\224\178\174\224\178\190\224\178\161\224\178\191\224\178\149\
        \\224\179\138\224\178\179\224\179\141\224\178\179\224\178\178\224\179\129 \224\178\133\
        \\224\178\168\224\179\129\224\178\181\224\179\129 \224\178\174\224\178\190\224\178\161\
        \\224\178\191\224\178\149\224\179\138\224\178\161\224\179\129\224\178\164\224\179\141\
        \\224\178\164\224\178\166\224\179\134.",
       ""),
      ("ml", "mal", "Mlym",
       "\224\180\137\224\180\130 \224\180\133\224\180\178\224\181\141\224\180\178\224\181\134\
        \\224\180\153\224\181\141\224\180\149\224\180\191\224\181\189 \224\180\170\224\180\149\
        \\224\181\141\224\180\183\224\181\135 \224\180\149\224\180\190\224\180\176\224\180\163\
        \\224\180\130 \224\180\142\224\180\153\224\181\141\224\180\149\224\180\191\224\181\189 \
        \\224\180\135\224\180\164\224\181\141 \224\180\133\224\180\164\224\181\141 \224\180\146\
        \\224\180\168\224\181\141\224\180\168\224\181\141 \224\180\176\224\180\163\224\181\141\
        \\224\180\159\224\181\141 \224\180\137\224\180\163\224\181\141\224\180\159\224\181\141 \
        \\224\180\137\224\180\163\224\181\141\224\180\159\224\180\190\224\180\175\224\180\191\
        \\224\180\176\224\181\129\224\180\168\224\181\141\224\180\168\224\181\129 \224\180\133\
        \\224\180\178\224\181\141\224\180\178 \224\180\133\224\180\164\224\181\134 \224\180\158\
        \\224\180\190\224\181\187 \224\180\168\224\181\128 \224\180\168\224\180\191\224\180\153\
        \\224\181\141\224\180\153\224\181\190 \224\180\158\224\180\153\224\181\141\224\180\153\
        \\224\181\190 \224\180\133\224\180\181\224\181\188 \224\180\142\224\180\168\224\181\141\
        \\224\180\177\224\181\134 \224\180\168\224\180\174\224\181\141\224\180\174\224\181\129\
        \\224\180\159\224\181\134 \224\180\135\224\181\189 \224\180\168\224\180\191\224\180\168\
        \\224\181\141\224\180\168\224\181\141 \224\180\181\224\180\176\224\181\134 \224\180\181\
        \\224\181\135\224\180\163\224\181\141\224\180\159\224\180\191 \224\180\149\224\181\130\
        \\224\180\159\224\181\134 \224\180\135\224\180\181\224\180\191\224\180\159\224\181\134 \
        \\224\180\133\224\180\181\224\180\191\224\180\159\224\181\134 \224\180\142\224\180\153\
        \\224\181\141\224\180\153\224\180\168\224\181\134 \224\180\142\224\180\168\224\181\141\
        \\224\180\164\224\181\141 \224\180\134\224\180\176\224\181\141 \224\180\142\224\180\181\
        \\224\180\191\224\180\159\224\181\134 \224\180\142\224\180\170\224\181\141\224\180\170\
        \\224\181\139\224\181\190 \224\180\181\224\180\179\224\180\176\224\181\134 \224\180\168\
        \\224\180\178\224\181\141\224\180\178 \224\180\181\224\180\178\224\180\191\224\180\175 \
        \\224\180\170\224\181\129\224\180\164\224\180\191\224\180\175 \224\180\174\224\180\178\
        \\224\180\175\224\180\190\224\180\179\224\180\130 \224\180\173\224\180\190\224\180\183 \
        \\224\180\170\224\181\129\224\180\184\224\181\141\224\180\164\224\180\149\224\180\130 \
        \\224\180\166\224\180\191\224\180\181\224\180\184\224\180\130",
       "\224\180\184\224\181\141\224\180\181\224\180\190\224\180\173\224\180\190\224\180\181\
        \\224\180\191\224\180\149 \224\180\173\224\180\190\224\180\183\224\180\190 \224\180\184\
        \\224\180\130\224\180\184\224\181\141\224\180\149\224\180\176\224\180\163\224\180\130 \
        \\224\180\174\224\180\178\224\180\175\224\180\190\224\180\179 \224\180\173\224\180\190\
        \\224\180\183\224\180\175\224\180\191\224\181\189 \224\180\142\224\180\180\224\181\129\
        \\224\180\164\224\180\191\224\180\175 \224\180\170\224\180\190\224\180\160\224\180\153\
        \\224\181\141\224\180\153\224\181\190 \224\180\149\224\181\131\224\180\164\224\181\141\
        \\224\180\175\224\180\174\224\180\190\224\180\175\224\180\191 \224\180\181\224\180\191\
        \\224\180\182\224\180\149\224\180\178\224\180\168\224\180\130 \224\180\154\224\181\134\
        \\224\180\175\224\181\141\224\180\175\224\180\190\224\180\168\224\181\129\224\180\130 \
        \\224\180\174\224\180\168\224\180\184\224\181\141\224\180\184\224\180\191\224\180\178\
        \\224\180\190\224\180\149\224\181\141\224\180\149\224\180\190\224\180\168\224\181\129\
        \\224\180\130 \224\180\149\224\180\174\224\181\141\224\180\170\224\181\141\224\180\175\
        \\224\181\130\224\180\159\224\181\141\224\180\159\224\180\177\224\181\129\224\180\149\
        \\224\180\179\224\181\134 \224\180\184\224\180\185\224\180\190\224\180\175\224\180\191\
        \\224\180\149\224\181\141\224\180\149\224\181\129\224\180\168\224\181\141\224\180\168\
        \\224\181\129.",
       ""),
      ("si", "sin", "Sinh",
       "\224\183\131\224\183\132 \224\183\132\224\183\157 \224\182\177\224\182\184\224\183\148\
        \\224\182\173\224\183\138 \224\182\184\224\182\154\224\183\138\224\182\177\224\183\146\
        \\224\183\131\224\183\143\224\182\175 \224\182\186\224\182\173\224\183\138 \224\182\177\
        \\224\182\184\224\183\138 \224\182\145\224\182\186 \224\182\184\224\183\153\224\182\186\
        \ \224\182\145\224\182\154 \224\182\175\224\183\153\224\182\154 \224\182\135\
        \\224\182\173 \224\182\173\224\183\146\224\182\182\224\183\154 \224\182\177\224\183\144\
        \\224\182\173 \224\182\148\224\183\128\224\183\138 \224\182\184\224\182\184 \
        \\224\182\148\224\182\182 \224\182\133\224\182\180\224\183\146 \224\182\148\224\183\128\
        \\224\183\148\224\182\177\224\183\138 \224\182\184\224\182\156\224\183\154 \224\182\133\
        \\224\182\180\224\183\154 \224\182\173\224\183\148\224\183\133 \224\182\184\224\182\173\
        \ \224\183\131\224\183\146\224\182\167 \224\182\175\224\182\154\224\183\138\224\183\128\
        \\224\183\143 \224\183\131\224\182\179\224\183\132\224\183\143 \224\183\131\224\182\184\
        \\224\182\159 \224\182\184\224\183\153\224\183\132\224\183\146 \224\182\145\224\183\132\
        \\224\183\146 \224\182\154\224\183\153\224\183\131\224\183\154\224\182\175 \224\182\154\
        \\224\183\148\224\182\184\224\182\154\224\183\138\224\182\175 \224\182\154\224\183\128\
        \\224\183\148\224\182\175 \224\182\154\224\183\156\224\183\132\224\183\154\224\182\175 \
        \\224\182\137\224\182\173\224\183\143 \224\183\132\224\183\156\224\182\179 \224\183\128\
        \\224\183\146\224\183\129\224\183\143\224\182\189 \224\182\177\224\183\128 \224\183\131\
        \\224\183\146\224\182\130\224\183\132\224\182\189 \224\182\183\224\183\143\224\183\130\
        \\224\183\143\224\183\128 \224\182\180\224\183\156\224\182\173 \224\182\175\224\183\146\
        \\224\182\177\224\182\186",
       "\224\183\131\224\183\138\224\183\128\224\183\143\224\182\183\224\183\143\224\183\128\
        \\224\183\146\224\182\154 \224\182\183\224\183\143\224\183\130\224\183\143 \224\183\131\
        \\224\183\144\224\182\154\224\183\131\224\183\147\224\182\184 \224\182\180\224\182\187\
        \\224\183\146\224\182\156\224\182\171\224\182\154\224\183\128\224\182\189\224\182\167 \
        \\224\183\131\224\183\146\224\182\130\224\183\132\224\182\189 \224\182\183\224\183\143\
        \\224\183\130\224\183\143\224\183\128\224\183\153\224\182\177\224\183\138 \224\182\189\
        \\224\183\146\224\182\186\224\183\143 \224\182\135\224\182\173\224\183\146 \224\182\180\
        \\224\183\153\224\183\133 \224\182\177\224\183\146\224\183\128\224\183\144\224\182\187\
        \\224\182\175\224\183\146\224\183\128 \224\183\128\224\183\146\224\183\129\224\183\138\
        \\224\182\189\224\183\154\224\183\130\224\182\171\224\182\186 \224\182\154\224\183\146\
        \\224\182\187\224\183\147\224\182\184\224\182\167 \224\183\131\224\183\132 \224\182\173\
        \\224\183\154\224\182\187\224\183\148\224\182\184\224\183\138 \224\182\156\224\183\144\
        \\224\182\177\224\183\147\224\182\184\224\182\167 \224\182\137\224\182\169 \224\183\131\
        \\224\182\189\224\183\131\224\182\186\224\183\146.",
       ""),
      ("th", "tha", "Thai",
       "\224\185\129\224\184\165\224\184\176 \224\184\171\224\184\163\224\184\183\224\184\173 \
        \\224\185\129\224\184\149\224\185\136 \224\185\128\224\184\158\224\184\163\224\184\178\
        \\224\184\176 \224\184\150\224\185\137\224\184\178 \224\184\167\224\185\136\224\184\178\
        \ \224\184\153\224\184\181\224\185\137 \224\184\153\224\184\177\224\185\137\224\184\153\
        \ \224\184\151\224\184\181\224\185\136 \224\184\139\224\184\182\224\185\136\224\184\135\
        \ \224\184\130\224\184\173\224\184\135 \224\185\131\224\184\153 \224\184\154\
        \\224\184\153 \224\184\136\224\184\178\224\184\129 \224\184\150\224\184\182\224\184\135\
        \ \224\185\128\224\184\158\224\184\183\224\185\136\224\184\173 \224\184\129\224\184\177\
        \\224\184\154 \224\185\130\224\184\148\224\184\162 \224\185\128\224\184\155\224\185\135\
        \\224\184\153 \224\184\173\224\184\162\224\184\185\224\185\136 \224\184\132\224\184\183\
        \\224\184\173 \224\184\161\224\184\181 \224\185\132\224\184\161\224\185\136 \
        \\224\185\131\224\184\138\224\185\136 \224\184\137\224\184\177\224\184\153 \224\184\132\
        \\224\184\184\224\184\147 \224\185\128\224\184\130\224\184\178 \224\185\128\224\184\163\
        \\224\184\178 \224\184\161\224\184\178\224\184\129 \224\184\153\224\185\137\224\184\173\
        \\224\184\162 \224\184\148\224\184\181 \224\185\131\224\184\171\224\184\141\224\185\136\
        \ \224\185\131\224\184\171\224\184\161\224\185\136 \224\184\160\224\184\178\224\184\169\
        \\224\184\178\224\185\132\224\184\151\224\184\162 \224\185\128\224\184\161\224\184\183\
        \\224\184\173\224\184\135 \224\184\132\224\184\153 \224\184\171\224\184\153\224\184\177\
        \\224\184\135\224\184\170\224\184\183\224\184\173 \224\185\128\224\184\167\224\184\165\
        \\224\184\178 \224\184\167\224\184\177\224\184\153",
       "\224\184\129\224\184\178\224\184\163\224\184\155\224\184\163\224\184\176\224\184\161\
        \\224\184\167\224\184\165\224\184\156\224\184\165\224\184\160\224\184\178\224\184\169\
        \\224\184\178\224\184\152\224\184\163\224\184\163\224\184\161\224\184\138\224\184\178\
        \\224\184\149\224\184\180\224\184\138\224\185\136\224\184\167\224\184\162\224\185\131\
        \\224\184\171\224\185\137\224\184\132\224\184\173\224\184\161\224\184\158\224\184\180\
        \\224\184\167\224\185\128\224\184\149\224\184\173\224\184\163\224\185\140\224\184\170\
        \\224\184\178\224\184\161\224\184\178\224\184\163\224\184\150\224\184\167\224\184\180\
        \\224\185\128\224\184\132\224\184\163\224\184\178\224\184\176\224\184\171\224\185\140\
        \\224\185\129\224\184\165\224\184\176\224\185\128\224\184\130\224\185\137\224\184\178\
        \\224\185\131\224\184\136\224\184\130\224\185\137\224\184\173\224\184\132\224\184\167\
        \\224\184\178\224\184\161\224\184\160\224\184\178\224\184\169\224\184\178\224\185\132\
        \\224\184\151\224\184\162\224\185\132\224\184\148\224\185\137\224\184\173\224\184\162\
        \\224\185\136\224\184\178\224\184\135\224\185\129\224\184\161\224\185\136\224\184\153\
        \\224\184\162\224\184\179\224\185\129\224\184\165\224\184\176\224\184\163\224\184\167\
        \\224\184\148\224\185\128\224\184\163\224\185\135\224\184\167",
       ""),
      ("lo", "lao", "Laoo",
       "\224\187\129\224\186\165\224\186\176 \224\186\171\224\186\188\224\186\183 \224\187\129\
        \\224\186\149\224\187\136 \224\187\128\224\186\158\224\186\178\224\186\176 \224\186\150\
        \\224\187\137\224\186\178 \224\186\167\224\187\136\224\186\178 \224\186\153\224\186\181\
        \\224\187\137 \224\186\153\224\186\177\224\187\137\224\186\153 \224\186\151\224\186\181\
        \\224\187\136 \224\187\128\224\186\138\224\186\180\224\187\136\224\186\135 \224\186\130\
        \\224\186\173\224\186\135 \224\187\131\224\186\153 \224\187\128\224\186\151\224\186\180\
        \\224\186\135 \224\186\136\224\186\178\224\186\129 \224\187\128\224\186\150\224\186\180\
        \\224\186\135 \224\187\128\224\186\158\224\186\183\224\187\136\224\186\173 \224\186\129\
        \\224\186\177\224\186\154 \224\187\130\224\186\148\224\186\141 \224\187\128\224\186\155\
        \\224\186\177\224\186\153 \224\186\162\224\186\185\224\187\136 \224\186\132\224\186\183\
        \ \224\186\161\224\186\181 \224\186\154\224\187\141\224\187\136 \224\187\129\
        \\224\186\161\224\187\136\224\186\153 \224\186\130\224\187\137\224\186\173\224\186\141 \
        \\224\187\128\224\186\136\224\186\187\224\187\137\224\186\178 \224\186\165\224\186\178\
        \\224\186\167 \224\186\158\224\186\167\224\186\129\224\187\128\224\186\174\224\186\187\
        \\224\186\178 \224\186\171\224\186\188\224\186\178\224\186\141 \224\187\156\224\187\137\
        \\224\186\173\224\186\141 \224\186\148\224\186\181 \224\187\131\224\186\171\224\186\141\
        \\224\187\136 \224\187\131\224\187\157\224\187\136 \224\186\158\224\186\178\224\186\170\
        \\224\186\178\224\186\165\224\186\178\224\186\167 \224\187\128\224\186\161\224\186\183\
        \\224\186\173\224\186\135 \224\186\132\224\186\187\224\186\153 \224\187\156\224\186\177\
        \\224\186\135\224\186\170\224\186\183 \224\187\128\224\186\167\224\186\165\224\186\178 \
        \\224\186\161\224\186\183\224\187\137",
       "\224\186\129\224\186\178\224\186\153\224\186\155\224\186\176\224\186\161\224\186\167\
        \\224\186\153\224\186\156\224\186\187\224\186\153\224\186\158\224\186\178\224\186\170\
        \\224\186\178\224\186\151\224\186\179\224\186\161\224\186\176\224\186\138\224\186\178\
        \\224\186\148\224\186\138\224\187\136\224\186\167\224\186\141\224\187\131\224\186\171\
        \\224\187\137\224\186\132\224\186\173\224\186\161\224\186\158\224\186\180\224\186\167\
        \\224\187\128\224\186\149\224\186\181\224\186\170\224\186\178\224\186\161\224\186\178\
        \\224\186\148\224\186\167\224\186\180\224\187\128\224\186\132\224\186\178\224\186\176\
        \\224\187\129\224\186\165\224\186\176\224\187\128\224\186\130\224\186\187\224\187\137\
        \\224\186\178\224\187\131\224\186\136\224\186\130\224\187\141\224\187\137\224\186\132\
        \\224\186\167\224\186\178\224\186\161\224\186\158\224\186\178\224\186\170\224\186\178\
        \\224\186\165\224\186\178\224\186\167\224\187\132\224\186\148\224\187\137\224\186\162\
        \\224\187\136\224\186\178\224\186\135\224\186\150\224\186\183\224\186\129\224\186\149\
        \\224\187\137\224\186\173\224\186\135.",
       ""),
      ("my", "mya", "Mymr",
       "\225\128\148\225\128\190\225\128\132\225\128\183\225\128\186 \225\128\158\225\128\173\
        \\225\128\175\225\128\183\225\128\153\225\128\159\225\128\175\225\128\144\225\128\186 \
        \\225\128\158\225\128\173\225\128\175\225\128\183\225\128\158\225\128\177\225\128\172\
        \\225\128\186 \225\128\128\225\128\188\225\128\177\225\128\172\225\128\132\225\128\183\
        \\225\128\186 \225\128\156\225\128\187\225\128\190\225\128\132\225\128\186 \225\128\159\
        \\225\128\175 \225\128\164 \225\128\145\225\128\173\225\128\175 \225\128\158\
        \\225\128\138\225\128\186 \225\128\128\225\128\173\225\128\175 \225\128\153\225\128\190\
        \ \225\128\144\225\128\189\225\128\132\225\128\186 \225\129\140 \225\128\161\
        \\225\128\144\225\128\189\225\128\128\225\128\186 \225\128\150\225\128\188\225\128\132\
        \\225\128\183\225\128\186 \225\128\150\225\128\188\225\128\133\225\128\186 \225\128\155\
        \\225\128\190\225\128\173 \225\128\153\225\128\159\225\128\175\225\128\144\225\128\186 \
        \\225\128\128\225\128\187\225\128\189\225\128\148\225\128\186\225\128\144\225\128\177\
        \\225\128\172\225\128\186 \225\128\158\225\128\132\225\128\186 \225\128\158\225\128\176\
        \ \225\128\128\225\128\187\225\128\189\225\128\148\225\128\186\225\128\175\225\128\149\
        \\225\128\186\225\128\144\225\128\173\225\128\175\225\128\183 \225\128\153\225\128\187\
        \\225\128\172\225\128\184 \225\128\148\225\128\138\225\128\186\225\128\184 \225\128\128\
        \\225\128\177\225\128\172\225\128\132\225\128\186\225\128\184 \225\128\128\225\128\188\
        \\225\128\174\225\128\184 \225\128\158\225\128\133\225\128\186 \225\128\153\225\128\188\
        \\225\128\148\225\128\186\225\128\153\225\128\172 \225\128\152\225\128\172\225\128\158\
        \\225\128\172\225\128\133\225\128\128\225\128\172\225\128\184 \225\128\153\225\128\188\
        \\225\128\173\225\128\175\225\128\183 \225\128\156\225\128\176 \225\128\133\225\128\172\
        \\225\128\161\225\128\175\225\128\149\225\128\186 \225\128\161\225\128\129\225\128\187\
        \\225\128\173\225\128\148\225\128\186 \225\128\148\225\128\177\225\128\183",
       "\225\128\158\225\128\152\225\128\172\225\128\157\225\128\152\225\128\172\225\128\158\
        \\225\128\172\225\128\133\225\128\128\225\128\172\225\128\184 \225\128\133\225\128\174\
        \\225\128\153\225\128\182\225\128\134\225\128\177\225\128\172\225\128\132\225\128\186\
        \\225\128\155\225\128\189\225\128\128\225\128\186\225\128\153\225\128\190\225\128\175\
        \\225\128\158\225\128\138\225\128\186 \225\128\128\225\128\189\225\128\148\225\128\186\
        \\225\128\149\225\128\187\225\128\176\225\128\144\225\128\172\225\128\153\225\128\187\
        \\225\128\172\225\128\184\225\128\161\225\128\172\225\128\184 \225\128\153\225\128\188\
        \\225\128\148\225\128\186\225\128\153\225\128\172\225\128\152\225\128\172\225\128\158\
        \\225\128\172\225\128\150\225\128\188\225\128\132\225\128\183\225\128\186 \225\128\155\
        \\225\128\177\225\128\184\225\128\158\225\128\172\225\128\184\225\128\145\225\128\172\
        \\225\128\184\225\128\158\225\128\177\225\128\172 \225\128\133\225\128\172\225\128\158\
        \\225\128\172\225\128\184\225\128\153\225\128\187\225\128\172\225\128\184\225\128\128\
        \\225\128\173\225\128\175 \225\128\144\225\128\173\225\128\128\225\128\187\225\128\133\
        \\225\128\189\225\128\172 \225\128\129\225\128\189\225\128\178\225\128\129\225\128\188\
        \\225\128\153\225\128\186\225\128\184\225\128\133\225\128\173\225\128\144\225\128\186\
        \\225\128\150\225\128\188\225\128\172\225\128\148\225\128\173\225\128\175\225\128\132\
        \\225\128\186\225\128\133\225\128\177\225\128\149\225\128\171\225\128\158\225\128\138\
        \\225\128\186\225\129\139",
       ""),
      ("km", "khm", "Khmr",
       "\225\158\147\225\158\183\225\158\132 \225\158\172 \225\158\148\225\159\137\225\158\187\
        \\225\158\147\225\159\146\225\158\143\225\159\130 \225\158\150\225\159\146\225\158\154\
        \\225\159\132\225\159\135 \225\158\148\225\159\146\225\158\154\225\158\159\225\158\183\
        \\225\158\147\225\158\148\225\158\190 \225\158\144\225\158\182 \225\158\147\225\159\129\
        \\225\159\135 \225\158\147\225\159\132\225\159\135 \225\158\138\225\159\130\225\158\155\
        \ \225\158\147\225\159\131 \225\158\128\225\159\146\225\158\147\225\158\187\225\158\132\
        \ \225\158\155\225\158\190 \225\158\150\225\158\184 \225\158\138\225\158\155\
        \\225\159\139 \225\158\159\225\158\152\225\159\146\225\158\154\225\158\182\225\158\148\
        \\225\159\139 \225\158\135\225\158\182\225\158\152\225\158\189\225\158\153 \225\158\138\
        \\225\159\132\225\158\153 \225\158\130\225\158\186 \225\158\152\225\158\182\225\158\147\
        \ \225\158\152\225\158\183\225\158\147 \225\158\148\225\158\182\225\158\145 \
        \\225\158\129\225\159\146\225\158\137\225\158\187\225\159\134 \225\158\162\225\159\146\
        \\225\158\147\225\158\128 \225\158\130\225\158\182\225\158\143\225\159\139 \225\158\153\
        \\225\158\190\225\158\132 \225\158\133\225\159\146\225\158\154\225\158\190\225\158\147 \
        \\225\158\143\225\158\183\225\158\133 \225\158\155\225\159\146\225\158\162 \225\158\146\
        \\225\159\134 \225\158\144\225\159\146\225\158\152\225\158\184 \225\158\151\225\158\182\
        \\225\158\159\225\158\182\225\158\129\225\159\146\225\158\152\225\159\130\225\158\154 \
        \\225\158\145\225\158\184\225\158\128\225\159\146\225\158\154\225\158\187\225\158\132 \
        \\225\158\152\225\158\147\225\158\187\225\158\159\225\159\146\225\158\159 \225\158\159\
        \\225\159\128\225\158\156\225\158\151\225\159\133 \225\158\150\225\159\129\225\158\155\
        \\225\158\156\225\159\129\225\158\155\225\158\182 \225\158\144\225\159\146\225\158\132\
        \\225\159\131",
       "\225\158\128\225\158\182\225\158\154\225\158\138\225\159\134\225\158\142\225\158\190\
        \\225\158\154\225\158\128\225\158\182\225\158\154\225\158\151\225\158\182\225\158\159\
        \\225\158\182\225\158\146\225\158\152\225\159\146\225\158\152\225\158\135\225\158\182\
        \\225\158\143\225\158\183\225\158\162\225\158\147\225\158\187\225\158\137\225\159\146\
        \\225\158\137\225\158\182\225\158\143\225\158\177\225\159\146\225\158\153\225\158\128\
        \\225\158\187\225\159\134\225\158\150\225\159\146\225\158\153\225\158\188\225\158\145\
        \\225\159\144\225\158\154\225\158\156\225\158\183\225\158\151\225\158\182\225\158\130 \
        \\225\158\147\225\158\183\225\158\132\225\158\153\225\158\155\225\159\139\225\158\162\
        \\225\158\143\225\159\146\225\158\144\225\158\148\225\158\145\225\158\138\225\159\130\
        \\225\158\155\225\158\159\225\158\154\225\158\159\225\159\129\225\158\154\225\158\135\
        \\225\158\182\225\158\151\225\158\182\225\158\159\225\158\182\225\158\129\225\159\146\
        \\225\158\152\225\159\130\225\158\154\225\158\148\225\158\182\225\158\147\225\158\153\
        \\225\159\137\225\158\182\225\158\132\225\158\143\225\159\146\225\158\154\225\158\185\
        \\225\158\152\225\158\143\225\159\146\225\158\154\225\158\188\225\158\156\225\159\148",
       ""),
      ("ko", "kor", "Hang",
       "\236\157\180 \234\183\184 \236\160\128 \234\178\131 \236\136\152 \235\147\177 \235\147\164 \
        \\235\176\143 \236\151\144\236\132\156 \236\156\188\235\161\156 \235\161\156 \
        \\236\153\128 \234\179\188 \236\157\132 \235\165\188 \236\157\128 \235\138\148 \
        \\234\176\128 \236\151\144 \236\157\152 \235\143\132 \235\167\140 \234\185\140\
        \\236\167\128 \235\182\128\237\132\176 \235\179\180\235\139\164 \236\178\152\
        \\235\159\188 \234\176\153\236\157\180 \235\167\140\237\129\188 \235\149\140\
        \\235\172\184\236\151\144 \236\156\132\237\149\180 \235\140\128\237\149\156 \
        \\235\130\152 \235\132\136 \236\154\176\235\166\172 \234\183\184\235\147\164 \
        \\236\157\180\234\178\131 \234\183\184\234\178\131 \236\151\172\234\184\176 \
        \\234\177\176\234\184\176 \236\150\180\235\148\148 \236\150\184\236\160\156 \
        \\235\136\132\234\181\172 \235\172\180\236\151\135 \234\183\184\235\166\172\234\179\160\
        \ \234\183\184\235\159\172\235\130\152 \235\152\144\235\138\148 \234\183\184\
        \\235\158\152\236\132\156 \237\149\152\236\167\128\235\167\140",
       "\236\158\144\236\151\176\236\150\180 \236\178\152\235\166\172\235\138\148 \236\187\180\
        \\237\147\168\237\132\176\234\176\128 \237\149\156\234\181\173\236\150\180\235\161\156 \
        \\236\158\145\236\132\177\235\144\156 \235\172\184\236\132\156\235\165\188 \236\160\149\
        \\237\153\149\237\149\152\234\178\140 \235\182\132\236\132\157\237\149\152\234\179\160 \
        \\236\157\180\237\149\180\237\149\160 \236\136\152 \236\158\136\235\143\132\235\161\157\
        \ \235\143\132\236\153\128\236\164\141\235\139\136\235\139\164.",
       ""),
      ("ja", "jpn", "Jpan",
       "\227\129\174 \227\129\171 \227\129\175 \227\130\146 \227\129\159 \227\129\140 \227\129\167 \
        \\227\129\166 \227\129\168 \227\129\151 \227\130\140 \227\129\149 \227\129\130\
        \\227\130\139 \227\129\132\227\130\139 \227\130\130 \227\129\153\227\130\139 \
        \\227\129\139\227\130\137 \227\129\170 \227\129\147\227\129\168 \227\129\168\
        \\227\129\151\227\129\166 \227\129\132 \227\130\140\227\130\139 \227\129\170\
        \\227\129\169 \227\129\170\227\129\163 \227\129\170\227\129\132 \227\129\147\
        \\227\129\174 \227\129\159\227\130\129 \227\129\157\227\129\174 \227\130\136\
        \\227\129\134 \227\129\190\227\129\159 \227\130\130\227\129\174 \227\129\168\
        \\227\129\132\227\129\134 \227\129\130\227\130\138 \227\129\190\227\129\167 \
        \\227\129\170\227\130\139 \227\129\184 \227\129\139 \227\129\160 \227\129\147\
        \\227\130\140 \227\130\136\227\130\138 \227\129\190\227\129\153 \227\129\167\
        \\227\129\153 \227\129\167\227\129\141 \227\129\170\227\129\143 \231\167\129 \
        \\227\129\130\227\129\170\227\129\159 \229\189\188 \229\189\188\229\165\179 \
        \\231\167\129\227\129\159\227\129\161",
       "\232\135\170\231\132\182\232\168\128\232\170\158\229\135\166\231\144\134\227\129\175\
        \\227\130\179\227\131\179\227\131\148\227\131\165\227\131\188\227\130\191\227\129\140\
        \\230\151\165\230\156\172\232\170\158\227\129\167\230\155\184\227\129\139\227\130\140\
        \\227\129\159\230\150\135\231\171\160\227\130\146\230\173\163\231\162\186\227\129\171\
        \\232\167\163\230\158\144\227\129\151\231\144\134\232\167\163\227\129\153\227\130\139\
        \\227\129\147\227\129\168\227\130\146\229\143\175\232\131\189\227\129\171\227\129\151\
        \\227\129\190\227\129\153\227\128\130\229\164\154\227\129\143\227\129\174\231\143\190\
        \\228\187\163\227\129\174\227\130\183\227\130\185\227\131\134\227\131\160\227\129\175\
        \\227\128\129\229\141\152\232\170\158\227\130\132\230\150\135\227\130\146\232\135\170\
        \\229\139\149\231\154\132\227\129\171\232\170\141\232\173\152\227\129\151\229\136\134\
        \\233\161\158\227\129\153\227\130\139\227\129\159\227\130\129\227\129\171\232\168\128\
        \\232\170\158\227\131\162\227\131\135\227\131\171\227\130\146\228\189\191\231\148\168\
        \\227\129\151\227\129\166\227\129\132\227\129\190\227\129\153\227\128\130",
       ""),
      ("zh", "zho", "Hani",
       "\231\154\132 \228\186\134 \229\156\168 \230\152\175 \230\136\145 \230\156\137 \229\146\140 \
        \\229\176\177 \228\184\141 \228\186\186 \233\131\189 \228\184\128 \228\184\128\
        \\228\184\170 \228\184\138 \228\185\159 \229\190\136 \229\136\176 \232\175\180 \
        \\232\166\129 \229\142\187 \228\189\160 \228\188\154 \231\157\128 \230\178\161\
        \\230\156\137 \231\156\139 \229\165\189 \232\135\170\229\183\177 \232\191\153 \
        \\233\130\163 \228\187\150 \229\165\185 \229\174\131 \228\187\172 \230\136\145\
        \\228\187\172 \228\189\160\228\187\172 \228\187\150\228\187\172 \232\191\153\
        \\228\184\170 \233\130\163\228\184\170 \232\191\153\228\186\155 \233\130\163\
        \\228\186\155 \232\191\153\233\135\140 \233\130\163\233\135\140 \229\147\170\
        \\233\135\140 \228\187\128\228\185\136 \232\176\129 \228\184\186\228\187\128\
        \\228\185\136 \230\128\142\228\185\136 \229\155\160\228\184\186 \230\137\128\
        \\228\187\165 \229\166\130\230\158\156 \228\189\134\230\152\175 \230\136\150\
        \\232\128\133",
       "\232\135\170\231\132\182\232\175\173\232\168\128\229\164\132\231\144\134\228\189\191\
        \\232\174\161\231\174\151\230\156\186\232\131\189\229\164\159\229\135\134\231\161\174\
        \\229\156\176\229\136\134\230\158\144\229\146\140\231\144\134\232\167\163\228\184\173\
        \\230\150\135\228\185\166\229\134\153\231\154\132\230\150\135\230\156\172\228\184\142\
        \\230\150\135\230\161\163\227\128\130\232\174\184\229\164\154\231\142\176\228\187\163\
        \\231\179\187\231\187\159\228\189\191\231\148\168\231\187\159\232\174\161\230\150\185\
        \\230\179\149\229\146\140\232\175\173\232\168\128\230\168\161\229\158\139\230\157\165\
        \\232\135\170\229\138\168\232\175\134\229\136\171\232\175\141\232\175\173\227\128\129\
        \\229\143\165\229\173\144\228\187\165\229\143\138\233\135\141\232\166\129\228\191\161\
        \\230\129\175\227\128\130",
       ""),
      ("hy", "hye", "Armn",
       "\214\135 \213\175\213\161\213\180 \213\162\213\161\213\181\214\129 \213\184\214\128\213\184\
        \\213\190\213\176\213\165\213\191\214\135 \213\165\213\169\213\165 \213\184\214\128 \
        \\213\189\213\161 \213\164\213\161 \213\182\213\161 \213\161\213\181\213\189 \213\161\
        \\213\181\213\182 \213\180\213\165\213\175 \213\165\214\128\213\175\213\184\214\130 \
        \\213\165\214\128\213\165\214\132 \213\167 \213\165\213\182 \213\167\214\128 \213\175\
        \\213\172\213\171\213\182\213\171 \213\185\213\167 \213\161\213\181\213\184 \213\165\
        \\213\189 \213\164\213\184\214\130 \213\180\213\165\213\182\214\132 \213\164\213\184\
        \\214\130\214\132 \213\182\214\128\213\161\213\182\214\132 \213\171\213\180 \213\180\
        \\213\165\214\128 \213\180\213\165\213\187 \213\190\214\128\213\161 \213\176\213\161\
        \\213\180\213\161\214\128 \213\176\213\165\213\191 \213\161\213\181\213\189\213\191\
        \\213\165\213\178 \213\161\213\181\213\182\213\191\213\165\213\178 \213\171\213\182\
        \\213\185\213\186\213\165\213\189 \213\171\213\182\213\185 \213\184\213\190 \213\184\
        \\214\128\213\191\213\165\213\178 \213\165\214\128\213\162 \213\183\213\161\213\191 \
        \\213\172\213\161\213\190 \213\180\213\165\213\174 \213\182\213\184\214\128 \213\176\
        \\213\161\213\181\213\165\214\128\213\165\213\182 \213\172\213\165\213\166\213\184\
        \\214\130 \214\132\213\161\213\178\213\161\214\132 \213\180\213\161\214\128\213\164 \
        \\213\163\213\171\214\128\214\132 \214\133\214\128",
       "\212\178\213\182\213\161\213\175\213\161\213\182 \213\172\213\165\213\166\213\190\213\171 \
        \\213\180\213\183\213\161\213\175\213\184\214\130\213\180\213\168 \213\169\213\184\
        \\214\130\213\181\213\172 \213\167 \213\191\213\161\213\172\213\171\213\189 \213\176\
        \\213\161\213\180\213\161\213\175\213\161\214\128\213\163\213\171\213\185\213\182\
        \\213\165\214\128\213\171\213\182 \213\179\213\183\213\163\214\128\213\171\213\191 \
        \\213\190\213\165\214\128\213\172\213\184\214\130\213\174\213\165\213\172 \214\135 \
        \\213\176\213\161\213\189\213\175\213\161\213\182\213\161\213\172 \213\176\213\161\
        \\213\181\213\165\214\128\213\165\213\182\213\184\213\190 \213\163\214\128\213\190\
        \\213\161\213\174 \213\191\213\165\214\132\213\189\213\191\213\165\214\128\213\168\
        \\214\137",
       ""),
      ("ka", "kat", "Geor",
       "\225\131\147\225\131\144 \225\131\144\225\131\156 \225\131\155\225\131\144\225\131\146\
        \\225\131\160\225\131\144\225\131\155 \225\131\160\225\131\144\225\131\147\225\131\146\
        \\225\131\144\225\131\156 \225\131\151\225\131\163 \225\131\160\225\131\157\225\131\155\
        \ \225\131\148\225\131\161 \225\131\152\225\131\161 \225\131\148\225\131\160\
        \\225\131\151\225\131\152 \225\131\157\225\131\160\225\131\152 \225\131\161\225\131\144\
        \\225\131\155\225\131\152 \225\131\144\225\131\160\225\131\152\225\131\161 \225\131\152\
        \\225\131\167\225\131\157 \225\131\152\225\131\165\225\131\156\225\131\148\225\131\145\
        \\225\131\144 \225\131\144\225\131\160\225\131\144 \225\131\147\225\131\152\225\131\144\
        \\225\131\174 \225\131\155\225\131\148 \225\131\168\225\131\148\225\131\156 \
        \\225\131\169\225\131\149\225\131\148\225\131\156 \225\131\151\225\131\165\225\131\149\
        \\225\131\148\225\131\156 \225\131\152\225\131\161\225\131\152\225\131\156\225\131\152 \
        \\225\131\169\225\131\148\225\131\155\225\131\152 \225\131\169\225\131\149\225\131\148\
        \\225\131\156\225\131\152 \225\131\168\225\131\152 \225\131\150\225\131\148 \
        \\225\131\147\225\131\144\225\131\156 \225\131\155\225\131\147\225\131\148 \225\131\151\
        \\225\131\149\225\131\152\225\131\161 \225\131\151\225\131\144\225\131\156 \225\131\144\
        \\225\131\165 \225\131\152\225\131\165 \225\131\160\225\131\157\225\131\146\225\131\157\
        \\225\131\160 \225\131\160\225\131\144 \225\131\149\225\131\152\225\131\156 \
        \\225\131\161\225\131\144\225\131\147 \225\131\160\225\131\157\225\131\147\225\131\152\
        \\225\131\161 \225\131\171\225\131\144\225\131\154\225\131\152\225\131\144\225\131\156 \
        \\225\131\153\225\131\144\225\131\160\225\131\146\225\131\152 \225\131\147\225\131\152\
        \\225\131\147\225\131\152 \225\131\144\225\131\174\225\131\144\225\131\154\225\131\152 \
        \\225\131\165\225\131\144\225\131\160\225\131\151\225\131\163\225\131\154\225\131\152 \
        \\225\131\148\225\131\156\225\131\144 \225\131\165\225\131\144\225\131\154\225\131\144\
        \\225\131\165\225\131\152 \225\131\172\225\131\152\225\131\146\225\131\156\225\131\152 \
        \\225\131\147\225\131\160\225\131\157 \225\131\147\225\131\166\225\131\148",
       "\225\131\145\225\131\163\225\131\156\225\131\148\225\131\145\225\131\160\225\131\152\
        \\225\131\149\225\131\152 \225\131\148\225\131\156\225\131\152\225\131\161 \225\131\147\
        \\225\131\144\225\131\155\225\131\163\225\131\168\225\131\144\225\131\149\225\131\148\
        \\225\131\145\225\131\144 \225\131\153\225\131\157\225\131\155\225\131\158\225\131\152\
        \\225\131\163\225\131\162\225\131\148\225\131\160\225\131\148\225\131\145\225\131\161 \
        \\225\131\161\225\131\144\225\131\168\225\131\163\225\131\144\225\131\154\225\131\148\
        \\225\131\145\225\131\144\225\131\161 \225\131\144\225\131\171\225\131\154\225\131\148\
        \\225\131\149\225\131\161 \225\131\150\225\131\163\225\131\161\225\131\162\225\131\144\
        \\225\131\147 \225\131\146\225\131\144\225\131\144\225\131\144\225\131\156\225\131\144\
        \\225\131\154\225\131\152\225\131\150\225\131\157\225\131\156 \225\131\147\225\131\144 \
        \\225\131\146\225\131\144\225\131\152\225\131\146\225\131\157\225\131\156 \225\131\165\
        \\225\131\144\225\131\160\225\131\151\225\131\163\225\131\154 \225\131\148\225\131\156\
        \\225\131\144\225\131\150\225\131\148 \225\131\147\225\131\144\225\131\172\225\131\148\
        \\225\131\160\225\131\152\225\131\154\225\131\152 \225\131\162\225\131\148\225\131\165\
        \\225\131\161\225\131\162\225\131\148\225\131\145\225\131\152.",
       ""),
      ("am", "amh", "Ethi",
       "\225\138\165\225\138\147 \225\139\136\225\139\173\225\136\157 \225\140\141\225\138\149 \
        \\225\136\157\225\138\173\225\138\149\225\139\171\225\137\177\225\136\157 \225\138\168\
        \\225\136\134\225\138\144 \225\139\173\225\136\133 \225\139\171 \225\138\160\
        \\225\138\149\225\139\181 \225\136\129\225\136\136\225\137\181 \225\136\166\225\136\181\
        \\225\137\181 \225\138\144\225\139\141 \225\138\147\225\137\184\225\139\141 \
        \\225\138\144\225\137\160\225\136\173 \225\139\173\225\136\134\225\138\147\225\136\141 \
        \\225\138\160\225\139\173\225\139\176\225\136\136\225\136\157 \225\138\160\225\139\142 \
        \\225\138\165\225\138\148 \225\138\160\225\138\149\225\137\176 \225\138\165\225\138\155\
        \ \225\138\165\225\138\147\225\138\149\225\137\176 \225\138\165\225\138\144\225\136\177\
        \ \225\139\168\225\138\165\225\138\148 \225\139\168\225\138\165\225\138\155 \
        \\225\139\141\225\136\181\225\140\165 \225\136\139\225\139\173 \225\138\168 \
        \\225\138\165\225\136\181\225\138\168 \225\136\136 \225\140\139\225\136\173 \
        \\225\138\165\225\139\154\225\136\133 \225\138\165\225\139\154\225\139\171 \225\138\165\
        \\225\138\149\225\139\180\225\137\181 \225\136\157\225\138\149 \225\136\155\225\138\149\
        \ \225\139\168\225\137\181 \225\136\152\225\137\188 \225\137\160\225\140\163\
        \\225\136\157 \225\140\165\225\136\169 \225\137\181\225\136\141\225\137\133 \
        \\225\138\160\225\139\178\225\136\181 \225\138\160\225\136\155\225\136\173\225\138\155 \
        \\225\137\139\225\138\149\225\137\139 \225\138\168\225\137\176\225\136\155 \225\136\152\
        \\225\140\189\225\136\144\225\141\141 \225\140\138\225\139\156 \225\137\128\225\138\149",
       "\225\139\168\225\137\176\225\141\136\225\140\165\225\136\174 \225\137\139\225\138\149\
        \\225\137\139 \225\136\155\225\137\128\225\138\144\225\137\163\225\137\160\225\136\170\
        \\225\139\171 \225\138\174\225\136\157\225\141\146\225\139\141\225\137\176\225\136\174\
        \\225\137\189 \225\137\160\225\138\160\225\136\155\225\136\173\225\138\155 \225\139\168\
        \\225\137\176\225\140\187\225\141\137 \225\140\189\225\136\145\225\141\142\225\137\189\
        \\225\138\149 \225\137\160\225\137\181\225\138\173\225\138\173\225\136\141 \225\138\165\
        \\225\138\149\225\139\178\225\137\176\225\138\144\225\137\181\225\138\145\225\138\147 \
        \\225\138\165\225\138\149\225\139\178\225\136\168\225\139\177 \225\139\171\225\136\181\
        \\225\137\189\225\136\139\225\136\141\225\141\162",
       "")
    ])
end
