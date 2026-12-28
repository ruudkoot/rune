(* libraries: test/unit collections unicode nlp nlp/morph *)
(* Unit tests for lib/nlp M7: Stemmer (30 Snowball + Porter1 + Lancaster + Lovins) and Lemmatizer. *)
structure StemmerLemmatizerTests =
struct
  val check = Expect.that
  structure S = Stemmer
  structure L = Lemmatizer
  structure D = NlpDoc

  fun testRegistryAndBcp47 () =
    let
      val langs = S.allLanguages
    in
      check ("allLanguages has 33 entries", List.length langs = 33);
      check ("fromBcp47 en", S.fromBcp47 "en" = SOME S.English);
      check ("fromBcp47 en-US", S.fromBcp47 "en-US" = SOME S.English);
      check ("fromBcp47 pt-BR", S.fromBcp47 "pt-BR" = SOME S.Portuguese);
      check ("fromBcp47 nb-NO", S.fromBcp47 "nb-NO" = SOME S.Norwegian);
      check ("fromBcp47 sr-Cyrl", S.fromBcp47 "sr-Cyrl" = SOME S.Serbian);
      check ("fromBcp47 de-AT", S.fromBcp47 "de-AT" = SOME S.German);
      check ("fromBcp47 ar", S.fromBcp47 "ar" = SOME S.Arabic);
      check ("fromBcp47 hy", S.fromBcp47 "hy" = SOME S.Armenian);
      check ("fromBcp47 eu", S.fromBcp47 "eu" = SOME S.Basque);
      check ("fromBcp47 ca", S.fromBcp47 "ca" = SOME S.Catalan);
      check ("fromBcp47 da", S.fromBcp47 "da" = SOME S.Danish);
      check ("fromBcp47 nl", S.fromBcp47 "nl" = SOME S.Dutch);
      check ("fromBcp47 eo", S.fromBcp47 "eo" = SOME S.Esperanto);
      check ("fromBcp47 et", S.fromBcp47 "et" = SOME S.Estonian);
      check ("fromBcp47 fi", S.fromBcp47 "fi" = SOME S.Finnish);
      check ("fromBcp47 fr", S.fromBcp47 "fr" = SOME S.French);
      check ("fromBcp47 el", S.fromBcp47 "el" = SOME S.Greek);
      check ("fromBcp47 hi", S.fromBcp47 "hi" = SOME S.Hindi);
      check ("fromBcp47 hu", S.fromBcp47 "hu" = SOME S.Hungarian);
      check ("fromBcp47 id", S.fromBcp47 "id" = SOME S.Indonesian);
      check ("fromBcp47 ga", S.fromBcp47 "ga" = SOME S.Irish);
      check ("fromBcp47 it", S.fromBcp47 "it" = SOME S.Italian);
      check ("fromBcp47 lt", S.fromBcp47 "lt" = SOME S.Lithuanian);
      check ("fromBcp47 ne", S.fromBcp47 "ne" = SOME S.Nepali);
      check ("fromBcp47 ro", S.fromBcp47 "ro" = SOME S.Romanian);
      check ("fromBcp47 ru", S.fromBcp47 "ru" = SOME S.Russian);
      check ("fromBcp47 es", S.fromBcp47 "es" = SOME S.Spanish);
      check ("fromBcp47 sv", S.fromBcp47 "sv" = SOME S.Swedish);
      check ("fromBcp47 ta", S.fromBcp47 "ta" = SOME S.Tamil);
      check ("fromBcp47 tr", S.fromBcp47 "tr" = SOME S.Turkish);
      check ("fromBcp47 yi", S.fromBcp47 "yi" = SOME S.Yiddish);
      check ("fromBcp47 porter1", S.fromBcp47 "porter1" = SOME S.Porter1);
      check ("fromBcp47 lancaster", S.fromBcp47 "lancaster" = SOME S.Lancaster);
      check ("fromBcp47 lovins", S.fromBcp47 "lovins" = SOME S.Lovins);
      check ("fromBcp47 unknown zz", S.fromBcp47 "zz" = NONE);
      check ("stemWords batch",
        S.stemWords S.English ["running", "flies", "generously", "knives"]
        = ["run", "fli", "generous", "knive"])
    end

  fun testEnglishClassicalAndSnowball () =
    let
      val enPairs = [
        ("running", "run"),
        ("consign", "consign"),
        ("consigned", "consign"),
        ("consigning", "consign"),
        ("consignment", "consign"),
        ("generously", "generous"),
        ("organizationally", "organiz"),
        ("knives", "knive"),
        ("skis", "ski"),
        ("skies", "sky"),
        ("dying", "die"),
        ("lying", "lie"),
        ("tying", "tie"),
        ("idly", "idl"),
        ("gently", "gentl"),
        ("ugly", "ugli"),
        ("early", "earli"),
        ("only", "onli"),
        ("singly", "singl"),
        ("sky", "sky"),
        ("news", "news"),
        ("howe", "howe"),
        ("atlas", "atlas"),
        ("cosmos", "cosmos"),
        ("bias", "bias"),
        ("andes", "andes"),
        ("hopping", "hop"),
        ("hoping", "hope"),
        ("communicating", "communic"),
        ("dubayy", "dubayi")
      ]
      val p1Pairs = [
        ("caresses", "caress"),
        ("ponies", "poni"),
        ("ties", "ti"),
        ("caress", "caress"),
        ("cats", "cat"),
        ("feed", "feed"),
        ("agreed", "agre"),
        ("plastered", "plaster"),
        ("motor", "motor"),
        ("motoring", "motor"),
        ("conflated", "conflat"),
        ("troubled", "troubl"),
        ("sized", "size"),
        ("hopping", "hop"),
        ("tanned", "tan"),
        ("falling", "fall"),
        ("hissing", "hiss"),
        ("fizzed", "fizz"),
        ("failing", "fail"),
        ("filing", "file"),
        ("happy", "happi"),
        ("relational", "relat"),
        ("conditional", "condit"),
        ("rational", "ration"),
        ("generously", "gener"),
        ("communicating", "commun")
      ]
      val lancPairs = [
        ("maximizing", "maxim"),
        ("presumably", "presum"),
        ("multiply", "multiply"),
        ("provision", "provid"),
        ("owed", "ow"),
        ("saying", "say"),
        ("crying", "cry"),
        ("string", "string"),
        ("meant", "meant"),
        ("cement", "cem"),
        ("happiness", "happy"),
        ("workers", "work")
      ]
      val lovPairs = [
        ("nationally", "nat"),
        ("presumption", "presum"),
        ("absorption", "absorb"),
        ("dissolution", "dissolut"),
        ("running", "run"),
        ("happiness", "hap"),
        ("generalization", "general"),
        ("generously", "gener"),
        ("indices", "indic")
      ]
    in
      List.app (fn (w, e) => check ("English " ^ w, S.stem S.English w = e)) enPairs;
      List.app (fn (w, e) => check ("Porter1 " ^ w, S.stem S.Porter1 w = e)) p1Pairs;
      List.app (fn (w, e) => check ("Lancaster " ^ w, S.stem S.Lancaster w = e)) lancPairs;
      List.app (fn (w, e) => check ("Lovins " ^ w, S.stem S.Lovins w = e)) lovPairs
    end

  fun testGermanicAndRomance () =
    let
      val pairs = [
        (S.Danish, "indtager", "indtag"),
        (S.Danish, "b\195\184ger", "b\195\184g"),
        (S.Danish, "k\195\166rlighed", "k\195\166r"),
        (S.Dutch, "lichamelijk", "licham"),
        (S.Dutch, "huizen", "huiz"),
        (S.Dutch, "gebeurtenissen", "gebeurteniss"),
        (S.German, "sch\195\182nheit", "schonheit"),
        (S.German, "h\195\164user", "haus"),
        (S.German, "aufmerksamkeiten", "aufmerksam"),
        (S.German, "gro\195\159", "gross"),
        (S.Norwegian, "barna", "barn"),
        (S.Norwegian, "b\195\184ker", "b\195\184k"),
        (S.Norwegian, "kj\195\166rlighet", "kj\195\166r"),
        (S.Swedish, "hundarna", "hund"),
        (S.Swedish, "m\195\164nskligt", "m\195\164nsk"),
        (S.Swedish, "tidigaste", "tid"),
        (S.Yiddish, "\215\169\215\153\215\153\215\159", "\215\169\215\178\215\160"),
        (S.Yiddish, "\215\146\215\153\215\153\215\159", "\215\146\215\178"),
        (S.Yiddish, "\215\146\215\162\215\146\215\144\214\183\215\160\215\146\215\162\215\159", "\215\146\215\178"),
        (S.Yiddish, "\215\169\215\162\215\160\215\161\215\152\215\162", "\215\169\215\162\215\160"),
        (S.Yiddish, "\215\146\215\153\215\153\215\162\215\159", "\215\146\215\178\215\162\215\160"),
        (S.Catalan, "catalanes", "catalan"),
        (S.Catalan, "llibres", "llibr"),
        (S.Catalan, "feli\195\167ment", "feli\195\167"),
        (S.Catalan, "test", "test"),
        (S.French, "continuellement", "continuel"),
        (S.French, "chevaux", "cheval"),
        (S.French, "\195\169tudiant", "\195\169tudi"),
        (S.French, "\195\169", "\195\169"),
        (S.Italian, "abbandonatamente", "abbandonat"),
        (S.Italian, "giustizia", "giustiz"),
        (S.Italian, "citt\195\160", "citt"),
        (S.Portuguese, "portugueses", "portugues"),
        (S.Portuguese, "cora\195\167\195\181es", "cora\195\167\195\181"),
        (S.Portuguese, "cegue", "ceg"),
        (S.Romanian, "frumoase", "frumoas"),
        (S.Romanian, "b\196\131ie\200\155ii", "b\196\131ie\200\155"),
        (S.Spanish, "comiendo", "com"),
        (S.Spanish, "dici\195\169ndomelo", "diciendomel"),
        (S.Spanish, "\195\161rboles", "arbol")
      ]
    in
      List.app (fn (lang, w, e) => check ("Romance/Germanic " ^ w, S.stem lang w = e)) pairs
    end

  fun testSlavicUralicAndWorld () =
    let
      val pairs = [
        (S.Russian, "\208\191\208\187\208\176\209\130\208\184\208\187\208\176", "\208\191\208\187\208\176\209\130"),
        (S.Russian, "\209\135\208\184\209\130\208\176\209\142\209\137\208\184\208\185", "\209\135\208\184\209\130\208\176"),
        (S.Serbian, "\208\186\209\154\208\184\208\179\208\176\208\188\208\176", "knjig"),
        (S.Serbian, "prijateljima", "prijatelj"),
        (S.Lithuanian, "darbininkais", "darbinink"),
        (S.Lithuanian, "knygomis", "knyg"),
        (S.Lithuanian, "\197\190mon\196\151mis", "\197\190mon"),
        (S.Lithuanian, "akimis", "ak"),
        (S.Finnish, "talossansa", "talo"),
        (S.Finnish, "kirjoittaminen", "kirjoittamin"),
        (S.Finnish, "kissojen", "kiso"),
        (S.Hungarian, "h\195\161zakban", "h\195\161z"),
        (S.Hungarian, "bar\195\161taimmal", "bar\195\161t"),
        (S.Estonian, "majade", "maja"),
        (S.Estonian, "koolis", "kooli"),
        (S.Arabic, "\216\167\217\132\217\131\216\170\216\167\216\168", "\217\131\216\170\216\167\216\168"),
        (S.Arabic, "\217\133\217\131\216\170\216\168\216\167\216\170", "\217\133\217\131\216\170\216\168\216\167"),
        (S.Armenian, "\213\180\213\161\214\128\213\164\213\171\213\175", "\213\180\213\161\214\128\213\164"),
        (S.Armenian, "\213\161\213\183\213\173\213\161\213\191\213\161\213\182\214\132", "\213\161\213\183\213\173"),
        (S.Armenian, "\214\132\213\161\213\178\213\161\214\132\213\161\213\175\213\161\213\182", "\214\132\213\161\213\178\213\161\214\132"),
        (S.Basque, "etxetik", "etxet"),
        (S.Basque, "etxeko", "etxeko"),
        (S.Basque, "maitasuna", "mai"),
        (S.Basque, "ikasteko", "ikast"),
        (S.Basque, "txikiak", "txi"),
        (S.Esperanto, "hundojn", "hund"),
        (S.Esperanto, "parolanta", "parol"),
        (S.Greek, "\206\177\206\189\206\184\207\129\207\142\207\128\206\191\207\133\207\130", "\206\177\206\189\206\184\207\129\207\137\207\128"),
        (S.Greek, "\206\181\207\129\206\179\206\177\207\131\206\175\206\181\207\130", "\206\181\207\129\206\179\206\177\207\131\206\185"),
        (S.Greek, "\207\132\207\129\206\173\207\135\206\191\206\189\207\132\206\177\207\130", "\207\132\207\129\206\181\207\135"),
        (S.Hindi, "\224\164\178\224\164\161\224\164\188\224\164\149\224\164\191\224\164\175\224\165\139\224\164\130", "\224\164\178\224\164\161\224\164\188\224\164\149"),
        (S.Indonesian, "mengambil", "ambil"),
        (S.Indonesian, "pembelajaran", "ajar"),
        (S.Irish, "bhaile", "baile"),
        (S.Irish, "tithe", "tithe"),
        (S.Irish, "dt\195\173ortha", "t\195\173ortha"),
        (S.Nepali, "\224\164\173\224\164\168\224\165\135\224\164\149\224\165\139", "\224\164\173"),
        (S.Nepali, "\224\164\174\224\164\190\224\164\168\224\164\191\224\164\184\224\164\185\224\164\176\224\165\130", "\224\164\174\224\164\190\224\164\168\224\164\191\224\164\184"),
        (S.Tamil, "\224\174\174\224\174\176\224\174\153\224\175\141\224\174\149\224\174\179\224\175\141", "\224\174\174\224\174\176\224\174\153\224\175\141"),
        (S.Tamil, "\224\174\181\224\175\128\224\174\159\224\175\129\224\174\149\224\174\179\224\175\141", "\224\174\181\224\175\128\224\174\159\224\175\129"),
        (S.Turkish, "evlerimizden", "ev")
      ]
    in
      List.app (fn (lang, w, e) => check ("World/Slavic " ^ w, S.stem lang w = e)) pairs
    end

  fun testLemmatizer () =
    let
      fun dictLookup (p, w) =
        case (p, w) of
          (L.Noun, "goose") => true
        | (L.Noun, "child") => true
        | (L.Noun, "box") => true
        | (L.Noun, "study") => true
        | (L.Noun, "cat") => true
        | (L.Verb, "go") => true
        | (L.Verb, "be") => true
        | (L.Verb, "make") => true
        | (L.Verb, "run") => true
        | (L.Verb, "study") => true
        | (L.Adj, "good") => true
        | (L.Adj, "happy") => true
        | (L.Adj, "large") => true
        | (L.Adj, "big") => true
        | _ => false

      fun mockHunspell w =
        case w of
          "running" => ["run"]
        | "dogs" => ["dog"]
        | "am" => ["be"]
        | "better" => ["well", "good"]
        | _ => []

      val doc0 = D.empty "The children were running quickly!"
      val mkTok = fn (id, form, st, en, upos) => {
        id = id,
        form = form,
        span = {startByte = st, endByte = en},
        lemma = NONE,
        upos = SOME upos,
        xpos = NONE,
        feats = [],
        head = NONE,
        deprel = NONE,
        spaceAfter = true
      }
      val doc1 = D.withTokens (Vector.fromList [
        mkTok (0, "The", 0, 3, "DET"),
        mkTok (1, "children", 4, 12, "NOUN"),
        mkTok (2, "were", 13, 17, "AUX"),
        mkTok (3, "running", 18, 25, "VERB"),
        mkTok (4, "quickly", 26, 33, "ADV"),
        mkTok (5, "!", 33, 34, "PUNCT")
      ]) doc0
      val doc2 = L.lemmatizeDoc L.lemmatizeEnglish doc1
      val lemmas = List.map (fn t => Option.getOpt (#lemma t, "")) (Vector.foldr (op ::) [] (D.tokens doc2))
    in
      check ("uposToPos NOUN", L.uposToPos "NOUN" = L.Noun);
      check ("uposToPos propn", L.uposToPos "propn" = L.Noun);
      check ("uposToPos VERB", L.uposToPos "VERB" = L.Verb);
      check ("uposToPos AUX", L.uposToPos "AUX" = L.Verb);
      check ("uposToPos ADJ", L.uposToPos "ADJ" = L.Adj);
      check ("uposToPos ADV", L.uposToPos "ADV" = L.Adv);
      check ("uposToPos PUNCT", L.uposToPos "PUNCT" = L.Other);

      check ("Noun children", L.lemmatizeEnglish L.Noun "children" = "child");
      check ("Noun Geese", L.lemmatizeEnglish L.Noun "Geese" = "goose");
      check ("Noun crises", L.lemmatizeEnglish L.Noun "crises" = "crisis");
      check ("Noun knives", L.lemmatizeEnglish L.Noun "knives" = "knife");
      check ("Noun boxes", L.lemmatizeEnglish L.Noun "boxes" = "box");
      check ("Noun cities", L.lemmatizeEnglish L.Noun "cities" = "city");
      check ("Noun cats", L.lemmatizeEnglish L.Noun "cats" = "cat");
      check ("Noun sheep", L.lemmatizeEnglish L.Noun "sheep" = "sheep");

      check ("Verb went", L.lemmatizeEnglish L.Verb "went" = "go");
      check ("Verb were", L.lemmatizeEnglish L.Verb "were" = "be");
      check ("Verb running", L.lemmatizeEnglish L.Verb "running" = "run");
      check ("Verb stopped", L.lemmatizeEnglish L.Verb "stopped" = "stop");
      check ("Verb making", L.lemmatizeEnglish L.Verb "making" = "make");
      check ("Verb loved", L.lemmatizeEnglish L.Verb "loved" = "love");
      check ("Verb studied", L.lemmatizeEnglish L.Verb "studied" = "study");
      check ("Verb dying", L.lemmatizeEnglish L.Verb "dying" = "die");
      check ("Verb watches", L.lemmatizeEnglish L.Verb "watches" = "watch");

      check ("Adj better", L.lemmatizeEnglish L.Adj "better" = "good");
      check ("Adj biggest", L.lemmatizeEnglish L.Adj "biggest" = "big");
      check ("Adj happiest", L.lemmatizeEnglish L.Adj "happiest" = "happy");
      check ("Adj nicer", L.lemmatizeEnglish L.Adj "nicer" = "nice");
      check ("Adv better", L.lemmatizeEnglish L.Adv "better" = "well");
      check ("Adv quickly", L.lemmatizeEnglish L.Adv "quickly" = "quickly");
      check ("Other empty", L.lemmatizeEnglish L.Other "" = "");

      check ("morphy geese", L.morphy {lookup = dictLookup} L.Noun "geese" = "goose");
      check ("morphy boxes", L.morphy {lookup = dictLookup} L.Noun "boxes" = "box");
      check ("morphy studies", L.morphy {lookup = dictLookup} L.Noun "studies" = "study");
      check ("morphy running", L.morphy {lookup = dictLookup} L.Verb "running" = "run");
      check ("morphy making", L.morphy {lookup = dictLookup} L.Verb "making" = "make");
      check ("morphy happiest", L.morphy {lookup = dictLookup} L.Adj "happiest" = "happy");
      check ("morphy better", L.morphy {lookup = dictLookup} L.Adj "better" = "good");
      check ("morphy unknown", L.morphy {lookup = dictLookup} L.Noun "blargle" = "blargle");

      check ("fromStemFn running", L.fromStemFn mockHunspell L.Verb "running" = "run");
      check ("fromStemFn Dogs", L.fromStemFn mockHunspell L.Noun "Dogs" = "dog");
      check ("fromStemFn better Adj", L.fromStemFn mockHunspell L.Adj "better" = "good");
      check ("fromStemFn fallback", L.fromStemFn mockHunspell L.Other "Hello" = "hello");

      check ("lemmatizeDoc",
        lemmas = ["the", "child", "be", "run", "quickly", "!"])
    end

  fun testAuditRegressions () =
    let
      fun repeatStr (s, k) = String.concat (List.tabulate (k, fn _ => s))
      val snowPairs = [
        (* Porter1 y -> Y after non-initial vowels *)
        (S.Porter1, "conveyance", "convey"),
        (S.Porter1, "annoyance", "annoy"),
        (S.Porter1, "enjoyment", "enjoy"),
        (S.Porter1, "deployment", "deploy"),
        (S.Porter1, "employment", "employ"),
        (* French amment/emment -> verb fallback + aigue *)
        (S.French, "constamment", "const"),
        (S.French, "couramment", "cour"),
        (S.French, "\195\169videmment", "\195\169vident"),
        (S.French, "aigu\195\171", "aigu"),
        (* Spanish RV on V-C and C-V words *)
        (S.Spanish, "abriendo", "abriend"),
        (S.Spanish, "amando", "amand"),
        (S.Spanish, "orar", "orar"),
        (S.Spanish, "usar", "usar"),
        (S.Spanish, "ve\195\173a", "vei"),
        (S.Spanish, "peor", "peor"),
        (S.Spanish, "dici\195\169ndoselo", "dic"),
        (* Portuguese RV + residual_form *)
        (S.Portuguese, "grande", "grand"),
        (S.Portuguese, "verde", "verd"),
        (S.Portuguese, "fique", "fiqu"),
        (S.Portuguese, "cegue", "ceg"),
        (S.Portuguese, "ceguei", "cegu"),
        (S.Portuguese, "a\195\169reo", "a\195\169r"),
        (S.Portuguese, "amando", "amand"),
        (S.Portuguese, "orar", "orar"),
        (S.Portuguese, "ague", "agu"),
        (* Italian RV *)
        (S.Italian, "aprendo", "aprend"),
        (S.Italian, "amando", "amand"),
        (S.Italian, "orare", "orar"),
        (S.Italian, "vendendoglielo", "vend"),
        (* Finnish VI (V + i) check for siin/den + possessive/case backtracking *)
        (S.Finnish, "taloisiin", "talo"),
        (S.Finnish, "kapasiin", "kapas"),
        (S.Finnish, "taloosiin", "taloos"),
        (S.Finnish, "vapaiden", "vapa"),
        (S.Finnish, "talossaan", "talo"),
        (S.Finnish, "talolleen", "talo"),
        (S.Finnish, "talotta", "talot"),
        (S.Finnish, "opettaja", "opettaj"),
        (* Lancaster city3s. rule *)
        (S.Lancaster, "analytic", "analys")
      ]
      val longEs = repeatStr ("\195\159", 2000)
      val longAtilde = repeatStr ("\195\163", 2000)
      val longEdia = repeatStr ("\195\171", 2000)
      fun scarfLookup (L.Noun, "scarf") = true
        | scarfLookup _ = false
      fun unicodeStem w = if w = "caf\195\169s" then ["caf\195\169"] else []
    in
      List.app (fn (lang, w, e) => check ("Audit Snowball " ^ w, S.stem lang w = e)) snowPairs;
      check ("O(n) long German eszett", String.size (S.stem S.German longEs) = 4000);
      check ("O(n) long Portuguese atilde", String.size (S.stem S.Portuguese longAtilde) = 4000);
      check ("O(n) long French ediaeresis", String.size (S.stem S.French longEdia) = 3998);
      check ("Lemmatizer -ying verbs",
        L.lemmatizeEnglish L.Verb "playing" = "play"
        andalso L.lemmatizeEnglish L.Verb "studying" = "study"
        andalso L.lemmatizeEnglish L.Verb "crying" = "cry"
        andalso L.lemmatizeEnglish L.Verb "flying" = "fly"
        andalso L.lemmatizeEnglish L.Verb "trying" = "try"
        andalso L.lemmatizeEnglish L.Verb "saying" = "say"
        andalso L.lemmatizeEnglish L.Verb "dying" = "die"
        andalso L.lemmatizeEnglish L.Verb "died" = "die"
        andalso L.lemmatizeEnglish L.Verb "lied" = "lie"
        andalso L.lemmatizeEnglish L.Verb "tied" = "tie");
      check ("Lemmatizer -men non-man nouns",
        L.lemmatizeEnglish L.Noun "omen" = "omen"
        andalso L.lemmatizeEnglish L.Noun "specimen" = "specimen"
        andalso L.lemmatizeEnglish L.Noun "abdomen" = "abdomen"
        andalso L.lemmatizeEnglish L.Noun "firemen" = "fireman");
      check ("Lemmatizer Unicode case-folding and morphy -ves",
        L.lemmatizeEnglish L.Other "CAF\195\137" = "caf\195\169"
        andalso L.fromStemFn unicodeStem L.Noun "CAF\195\137S" = "caf\195\169"
        andalso L.morphy {lookup = scarfLookup} L.Noun "scarves" = "scarf")
    end

  val tests =
    Test.describe "nlp/stemmer_lemmatizer"
      [Test.it "registry-and-bcp47" testRegistryAndBcp47,
       Test.it "english-classical-and-snowball" testEnglishClassicalAndSnowball,
       Test.it "germanic-and-romance" testGermanicAndRomance,
       Test.it "slavic-uralic-and-world" testSlavicUralicAndWorld,
       Test.it "lemmatizer" testLemmatizer,
       Test.it "audit-regressions" testAuditRegressions]
end

structure StemmerLemmatizerMain = Main (struct val name = "nlp/stemmer_lemmatizer" val tests = StemmerLemmatizerTests.tests end)
val () = StemmerLemmatizerMain.main ()
