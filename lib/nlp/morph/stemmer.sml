(* Multi-language Snowball 2.2/3.0 stemmers plus Porter1, Lancaster, and Lovins
   English stemmers (docs/plans/lib/nlp.md, M7).

   Implements: STEMMER *)
structure Stemmer :> STEMMER =
struct
  datatype language =
      Arabic
    | Armenian
    | Basque
    | Catalan
    | Danish
    | Dutch
    | English
    | Esperanto
    | Estonian
    | Finnish
    | French
    | German
    | Greek
    | Hindi
    | Hungarian
    | Indonesian
    | Irish
    | Italian
    | Lithuanian
    | Nepali
    | Norwegian
    | Portuguese
    | Romanian
    | Russian
    | Serbian
    | Spanish
    | Swedish
    | Tamil
    | Turkish
    | Yiddish
    | Porter1
    | Lancaster
    | Lovins

  val allLanguages : language list = [
    Arabic, Armenian, Basque, Catalan, Danish, Dutch,
    English, Esperanto, Estonian, Finnish, French, German,
    Greek, Hindi, Hungarian, Indonesian, Irish, Italian,
    Lithuanian, Nepali, Norwegian, Portuguese, Romanian,
    Russian, Serbian, Spanish, Swedish, Tamil, Turkish, Yiddish,
    Porter1, Lancaster, Lovins
  ]

  fun toLowerAscii s = String.map Char.toLower s

  fun langFromCode code =
    case code of
      "ar" => SOME Arabic
    | "ara" => SOME Arabic
    | "arabic" => SOME Arabic
    | "hy" => SOME Armenian
    | "hye" => SOME Armenian
    | "arm" => SOME Armenian
    | "armenian" => SOME Armenian
    | "eu" => SOME Basque
    | "eus" => SOME Basque
    | "baq" => SOME Basque
    | "basque" => SOME Basque
    | "ca" => SOME Catalan
    | "cat" => SOME Catalan
    | "catalan" => SOME Catalan
    | "da" => SOME Danish
    | "dan" => SOME Danish
    | "danish" => SOME Danish
    | "nl" => SOME Dutch
    | "nld" => SOME Dutch
    | "dut" => SOME Dutch
    | "dutch" => SOME Dutch
    | "en" => SOME English
    | "eng" => SOME English
    | "english" => SOME English
    | "eo" => SOME Esperanto
    | "epo" => SOME Esperanto
    | "esperanto" => SOME Esperanto
    | "et" => SOME Estonian
    | "est" => SOME Estonian
    | "estonian" => SOME Estonian
    | "fi" => SOME Finnish
    | "fin" => SOME Finnish
    | "finnish" => SOME Finnish
    | "fr" => SOME French
    | "fra" => SOME French
    | "fre" => SOME French
    | "french" => SOME French
    | "de" => SOME German
    | "deu" => SOME German
    | "ger" => SOME German
    | "german" => SOME German
    | "el" => SOME Greek
    | "ell" => SOME Greek
    | "gre" => SOME Greek
    | "greek" => SOME Greek
    | "hi" => SOME Hindi
    | "hin" => SOME Hindi
    | "hindi" => SOME Hindi
    | "hu" => SOME Hungarian
    | "hun" => SOME Hungarian
    | "hungarian" => SOME Hungarian
    | "id" => SOME Indonesian
    | "ind" => SOME Indonesian
    | "indonesian" => SOME Indonesian
    | "ga" => SOME Irish
    | "gle" => SOME Irish
    | "irish" => SOME Irish
    | "it" => SOME Italian
    | "ita" => SOME Italian
    | "italian" => SOME Italian
    | "lt" => SOME Lithuanian
    | "lit" => SOME Lithuanian
    | "lithuanian" => SOME Lithuanian
    | "ne" => SOME Nepali
    | "nep" => SOME Nepali
    | "nepali" => SOME Nepali
    | "no" => SOME Norwegian
    | "nb" => SOME Norwegian
    | "nn" => SOME Norwegian
    | "nor" => SOME Norwegian
    | "nob" => SOME Norwegian
    | "nno" => SOME Norwegian
    | "norwegian" => SOME Norwegian
    | "pt" => SOME Portuguese
    | "por" => SOME Portuguese
    | "portuguese" => SOME Portuguese
    | "ro" => SOME Romanian
    | "ron" => SOME Romanian
    | "rum" => SOME Romanian
    | "romanian" => SOME Romanian
    | "ru" => SOME Russian
    | "rus" => SOME Russian
    | "russian" => SOME Russian
    | "sr" => SOME Serbian
    | "srp" => SOME Serbian
    | "serbian" => SOME Serbian
    | "es" => SOME Spanish
    | "spa" => SOME Spanish
    | "spanish" => SOME Spanish
    | "sv" => SOME Swedish
    | "swe" => SOME Swedish
    | "swedish" => SOME Swedish
    | "ta" => SOME Tamil
    | "tam" => SOME Tamil
    | "tamil" => SOME Tamil
    | "tr" => SOME Turkish
    | "tur" => SOME Turkish
    | "turkish" => SOME Turkish
    | "yi" => SOME Yiddish
    | "yid" => SOME Yiddish
    | "yiddish" => SOME Yiddish
    | "porter" => SOME Porter1
    | "porter1" => SOME Porter1
    | "lancaster" => SOME Lancaster
    | "lovins" => SOME Lovins
    | _ => NONE

  fun fromBcp47 (raw : string) : language option =
    let
      val low = toLowerAscii raw
    in
      case Bcp47.parse raw of
        SOME tag => langFromCode (toLowerAscii (#language tag))
      | NONE => langFromCode low
    end

  (* ---- Paice/Husk (1990) Lancaster stemmer ---- *)
  local
    fun isVowelCh c =
      c = #"a" orelse c = #"e" orelse c = #"i" orelse c = #"o" orelse c = #"u"

    fun hasVowelAt (s, i) =
      let
        val c = String.sub (s, i)
      in
        isVowelCh c orelse (c = #"y" andalso i > 0 andalso not (isVowelCh (String.sub (s, i - 1))))
      end

    fun isAcceptable stem =
      let
        val n = String.size stem
      in
        if n = 0 then false
        else if isVowelCh (String.sub (stem, 0)) then n >= 2
        else
          let
            fun loop i =
              if i >= n then false
              else if hasVowelAt (stem, i) then true
              else loop (i + 1)
          in
            n >= 3 andalso loop 0
          end
      end

    (* Rule: (reversedEnding, intactOnly, delCount, appendStr, continueFlag) *)
    val lancasterRules : (string * bool * int * string * bool) list = [
      ("ai", true, 2, "", false),
      ("a", true, 1, "", false),
      ("bb", false, 1, "", false),
      ("citys", false, 3, "s", false),
      ("ci", false, 2, "", true),
      ("cnc", false, 1, "t", true),
      ("c", false, 1, "", false),
      ("dd", false, 1, "", false),
      ("dei", false, 3, "y", true),
      ("deec", false, 2, "ss", false),
      ("dee", false, 1, "", false),
      ("de", false, 2, "", true),
      ("do", false, 1, "t", true),
      ("e", false, 1, "", true),
      ("feil", false, 1, "v", false),
      ("fi", false, 2, "", true),
      ("gni", false, 3, "", true),
      ("gai", false, 3, "y", false),
      ("ga", false, 2, "", true),
      ("gg", false, 1, "", false),
      ("ht", true, 2, "", false),
      ("hsiug", false, 5, "ct", false),
      ("hsi", false, 2, "", true),
      ("i", true, 1, "", false),
      ("i", false, 1, "y", true),
      ("j", false, 1, "d", false),
      ("k", false, 1, "c", false),
      ("la", false, 2, "", true),
      ("ll", false, 1, "", false),
      ("l", false, 1, "", false),
      ("mm", false, 1, "", false),
      ("m", true, 1, "", false),
      ("nois", false, 4, "j", true),
      ("no", false, 2, "", true),
      ("nn", false, 1, "", false),
      ("n", false, 1, "", false),
      ("pp", false, 1, "", false),
      ("p", false, 1, "", false),
      ("r", false, 1, "", false),
      ("re", false, 2, "", true),
      ("ra", false, 2, "", true),
      ("rr", false, 1, "", false),
      ("s", false, 1, "", true),
      ("si", false, 2, "", true),
      ("ss", false, 1, "", false),
      ("ta", false, 2, "", true),
      ("te", false, 2, "", true),
      ("ti", false, 2, "", true),
      ("tt", false, 1, "", false),
      ("t", false, 1, "", false),
      ("u", true, 1, "", false),
      ("u", false, 1, "", true),
      ("v", false, 1, "f", false),
      ("yl", false, 2, "", true),
      ("y", false, 1, "", true),
      ("z", false, 1, "s", false)
    ]

    val fullLancaster : (string * bool * int * string * bool) list = [
      ("ai", true, 2, "", false),
      ("a", true, 1, "", false),
      ("bb", false, 1, "", false),
      ("citys", false, 3, "s", false),
      ("ci", false, 2, "", true),
      ("cnc", false, 1, "t", true),
      ("c", false, 1, "", false),
      ("dd", false, 1, "", false),
      ("dei", false, 3, "y", true),
      ("deec", false, 2, "ss", false),
      ("dee", false, 1, "", false),
      ("de", false, 2, "", true),
      ("do", false, 1, "t", true),
      ("e", false, 1, "", true),
      ("feil", false, 1, "v", false),
      ("fi", false, 2, "", true),
      ("gni", false, 3, "", true),
      ("gai", false, 3, "y", false),
      ("ga", false, 2, "", true),
      ("gg", false, 1, "", false),
      ("ht", true, 2, "", false),
      ("hsiug", false, 5, "ct", false),
      ("hsi", false, 2, "", true),
      ("i", true, 1, "", false),
      ("i", false, 1, "y", true),
      ("ji", false, 1, "d", false),
      ("juf", false, 1, "s", true),
      ("ju", false, 1, "d", false),
      ("jo", false, 1, "d", false),
      ("jeh", false, 1, "r", false),
      ("jrev", false, 1, "t", false),
      ("jsim", false, 2, "t", false),
      ("jn", false, 1, "d", false),
      ("j", false, 1, "s", false),
      ("lbaifi", false, 6, "", false),
      ("lbai", false, 4, "y", false),
      ("lba", false, 3, "", true),
      ("lbi", false, 3, "", false),
      ("lib", false, 2, "l", true),
      ("lc", false, 1, "", false),
      ("lufi", false, 4, "y", false),
      ("luf", false, 3, "", true),
      ("lu", false, 2, "", false),
      ("lai", false, 3, "", true),
      ("lau", false, 3, "", true),
      ("la", false, 2, "", true),
      ("ll", false, 1, "", false),
      ("mui", false, 3, "", false),
      ("mu", true, 2, "", false),
      ("msi", false, 3, "", true),
      ("mm", false, 1, "", false),
      ("nois", false, 4, "j", true),
      ("noix", false, 4, "ct", false),
      ("no", false, 2, "", true),
      ("nai", false, 3, "", true),
      ("na", false, 2, "", true),
      ("nee", false, 0, "", false),
      ("ne", false, 2, "", true),
      ("nn", false, 1, "", false),
      ("pihs", false, 4, "", true),
      ("pp", false, 1, "", false),
      ("re", false, 2, "", true),
      ("rae", false, 0, "", false),
      ("ra", false, 2, "", false),
      ("ro", false, 2, "", true),
      ("ru", false, 2, "", true),
      ("rr", false, 1, "", false),
      ("rt", false, 1, "", true),
      ("rei", false, 3, "y", true),
      ("sei", false, 3, "y", true),
      ("sis", false, 2, "", false),
      ("si", false, 2, "", true),
      ("ssen", false, 4, "", true),
      ("ss", false, 0, "", false),
      ("suo", false, 3, "", true),
      ("su", true, 2, "", false),
      ("s", true, 1, "", true),
      ("s", false, 0, "", false),
      ("tacilp", false, 4, "y", false),
      ("ta", false, 2, "", true),
      ("tnem", false, 4, "", true),
      ("tne", false, 3, "", true),
      ("tna", false, 3, "", true),
      ("tpir", false, 2, "b", false),
      ("tpros", false, 2, "b", false),
      ("tcud", false, 1, "", false),
      ("tpmus", false, 2, "", false),
      ("tpec", false, 2, "iv", false),
      ("tulo", false, 2, "v", false),
      ("tsis", false, 0, "", false),
      ("tsi", false, 3, "", true),
      ("tt", false, 1, "", false),
      ("uqi", false, 3, "", false),
      ("ugo", false, 1, "", false),
      ("vis", false, 3, "j", true),
      ("vie", false, 3, "ief", false),
      ("vi", false, 2, "", true),
      ("ylb", false, 1, "", true),
      ("yli", false, 3, "y", true),
      ("ylp", false, 0, "", false),
      ("yl", false, 2, "", true),
      ("ygo", false, 1, "", false),
      ("yhp", false, 1, "", false),
      ("ymo", false, 1, "", false),
      ("ypo", false, 1, "", false),
      ("yti", false, 3, "", true),
      ("yte", false, 3, "", true),
      ("ytl", false, 2, "", false),
      ("yrtsi", false, 5, "", false),
      ("yra", false, 3, "", true),
      ("yro", false, 3, "", true),
      ("yfi", false, 3, "", false),
      ("ycn", false, 2, "t", true),
      ("yca", false, 3, "", true),
      ("zi", false, 2, "", true),
      ("zy", false, 1, "s", false)
    ]

    val _ = lancasterRules

    fun revStr s =
      let
        val n = String.size s
      in
        CharVector.tabulate (n, fn i => String.sub (s, n - 1 - i))
      end

    val compiledRules : (string * bool * int * string * bool) list vector =
      let
        val arr = Array.array (26, ([] : (string * bool * int * string * bool) list))
        fun ins r =
          let
            val (revEnd, intact, del, app, cont) = r
            val normalEnd = revStr revEnd
            val bucket = Char.ord (String.sub (revEnd, 0)) - Char.ord #"a"
          in
            if bucket >= 0 andalso bucket < 26 then
              Array.update (arr, bucket, Array.sub (arr, bucket) @ [(normalEnd, intact, del, app, cont)])
            else ()
          end
        val _ = List.app ins fullLancaster
      in
        Array.vector arr
      end

    fun endsWith (s, suf) =
      let
        val ns = String.size s
        val nq = String.size suf
      in
        ns >= nq andalso String.substring (s, ns - nq, nq) = suf
      end

    fun containsAnyVowel s =
      let
        val n = String.size s
        fun loop i =
          if i >= n then false
          else if hasVowelAt (s, i) then true
          else loop (i + 1)
      in
        loop 0
      end
  in
    fun lancaster (raw : string) : string =
      let
        val word = toLowerAscii raw
        val n = String.size word
      in
        if n < 3 orelse not (containsAnyVowel word) then word
        else
          let
            fun step (w, intact) =
              let
                val wn = String.size w
              in
                if wn = 0 then w
                else
                  let
                    val last = String.sub (w, wn - 1)
                    val idx = Char.ord last - Char.ord #"a"
                  in
                    if idx < 0 orelse idx >= 26 then w
                    else
                      let
                        fun tryRules [] = w
                          | tryRules ((suf, needIntact, del, app, cont) :: rest) =
                              if (not needIntact orelse intact) andalso endsWith (w, suf) then
                                if del = 0 andalso app = "" then w
                                else if wn >= del then
                                  let
                                    val next = String.substring (w, 0, wn - del) ^ app
                                  in
                                    if isAcceptable next then
                                      if cont then step (next, false) else next
                                    else tryRules rest
                                  end
                                else tryRules rest
                              else tryRules rest
                      in
                        tryRules (Vector.sub (compiledRules, idx))
                      end
                  end
              end
          in
            step (word, true)
          end
      end
  end

  (* ---- Lovins (1968) longest-match stemmer ---- *)
  local
    fun isVow c =
      c = #"a" orelse c = #"e" orelse c = #"i" orelse c = #"o" orelse c = #"u"

    fun checkCond (cond : string, stem : string) : bool =
      let
        val m = String.size stem
        fun ch i = String.sub (stem, i)
        fun hasVowAt k =
          isVow (ch k) orelse (ch k = #"y" andalso k > 0 andalso not (isVow (ch (k - 1))))
        fun hasVowelBefore idx =
          let
            fun lp k =
              if k >= idx then false
              else if hasVowAt k then true
              else lp (k + 1)
          in
            lp 0
          end
      in
        if m < 2 then false
        else
          case cond of
            "A" => true
          | "B" => m >= 3
          | "C" => m >= 4
          | "D" => m >= 5
          | "E" => ch (m - 1) <> #"e"
          | "F" => m >= 3 andalso ch (m - 1) <> #"e"
          | "G" => m >= 3 andalso ch (m - 1) = #"f"
          | "H" => ch (m - 1) = #"t" orelse (ch (m - 1) = #"l" andalso ch (m - 2) = #"l")
          | "I" => ch (m - 1) <> #"o" andalso ch (m - 1) <> #"e"
          | "J" => ch (m - 1) <> #"a" andalso ch (m - 1) <> #"e"
          | "K" => m >= 3 andalso (ch (m - 1) = #"l" orelse ch (m - 1) = #"i" orelse
                     (ch (m - 1) = #"e" andalso ch (m - 3) = #"u"))
          | "L" => ch (m - 1) <> #"u" andalso ch (m - 1) <> #"x" andalso
                     (ch (m - 1) <> #"s" orelse ch (m - 2) = #"o")
          | "M" => ch (m - 1) <> #"a" andalso ch (m - 1) <> #"c" andalso
                     ch (m - 1) <> #"e" andalso ch (m - 1) <> #"m"
          | "N" =>
              if m >= 4 andalso ch (m - 3) = #"s" then true
              else m >= 3 andalso ch (m - 3) <> #"s"
          | "O" => ch (m - 1) = #"l" orelse ch (m - 1) = #"i"
          | "P" => ch (m - 1) <> #"c"
          | "Q" => m >= 3 andalso ch (m - 1) <> #"l" andalso ch (m - 1) <> #"n"
          | "R" => ch (m - 1) = #"n" orelse ch (m - 1) = #"r"
          | "S" => (ch (m - 1) = #"r" andalso ch (m - 2) = #"d") orelse
                     (ch (m - 1) = #"t" andalso ch (m - 2) <> #"t")
          | "T" => ch (m - 1) = #"s" orelse (ch (m - 1) = #"t" andalso ch (m - 2) <> #"o")
          | "U" => ch (m - 1) = #"l" orelse ch (m - 1) = #"m" orelse
                     ch (m - 1) = #"n" orelse ch (m - 1) = #"r"
          | "V" => ch (m - 1) = #"c"
          | "W" => ch (m - 1) <> #"s" andalso ch (m - 1) <> #"u"
          | "X" => ch (m - 1) = #"l" orelse ch (m - 1) = #"i" orelse
                     (m >= 3 andalso ch (m - 1) = #"e" andalso ch (m - 3) = #"u")
          | "Y" => ch (m - 1) = #"n" andalso ch (m - 2) = #"i"
          | "Z" => ch (m - 1) <> #"f"
          | "AA" =>
              let val c = ch (m - 1)
              in c = #"d" orelse c = #"f" orelse c = #"l" orelse c = #"t" orelse
                 (m >= 3 andalso ch (m - 2) = #"p" andalso c = #"h") orelse
                 (m >= 3 andalso ch (m - 2) = #"t" andalso c = #"h") orelse
                 (m >= 3 andalso ch (m - 2) = #"e" andalso c = #"r") orelse
                 (m >= 3 andalso ch (m - 2) = #"o" andalso c = #"r") orelse
                 (m >= 3 andalso ch (m - 2) = #"e" andalso c = #"s")
              end
          | "BB" =>
              m >= 3 andalso not (ch (m - 1) = #"t" andalso ch (m - 2) = #"e" andalso ch (m - 3) = #"m")
              andalso not (m >= 4 andalso String.substring (stem, m - 4, 4) = "ryst")
          | "CC" => ch (m - 1) = #"l"
          | _ => (ignore hasVowelBefore; false)
      end

    val endings : (string * string) list = [
      (* Length 11 *)
      ("alistically", "B"), ("arizability", "A"), ("izationally", "B"),
      (* Length 10 *)
      ("antialness", "A"), ("arisations", "A"), ("arizations", "A"), ("entialness", "A"),
      (* Length 9 *)
      ("allically", "C"), ("antaneous", "A"), ("antiality", "A"), ("arisation", "A"),
      ("arization", "A"), ("ationally", "B"), ("ativeness", "A"), ("eableness", "E"),
      ("entations", "A"), ("entiality", "A"), ("entialize", "A"), ("entiation", "A"),
      ("ionalness", "A"), ("istically", "A"), ("itousness", "A"), ("izability", "A"),
      ("izational", "A"),
      (* Length 8 *)
      ("ableness", "A"), ("arizable", "A"), ("entation", "A"), ("entially", "A"),
      ("eousness", "A"), ("ibleness", "A"), ("icalness", "A"), ("ionalism", "A"),
      ("ionality", "A"), ("ionalize", "A"), ("iousness", "A"), ("izations", "A"),
      ("lessness", "A"),
      (* Length 7 *)
      ("ability", "A"), ("aically", "A"), ("alistic", "B"), ("alities", "A"),
      ("ariness", "E"), ("aristic", "A"), ("arizing", "A"), ("ateness", "A"),
      ("atingly", "A"), ("ational", "B"), ("atively", "A"), ("ativism", "A"),
      ("elihood", "E"), ("encible", "A"), ("entally", "A"), ("entials", "A"),
      ("entiate", "A"), ("entness", "A"), ("fulness", "A"), ("ibility", "A"),
      ("icalism", "A"), ("icalist", "A"), ("icality", "A"), ("icalize", "A"),
      ("ication", "G"), ("icianry", "A"), ("ination", "A"), ("ingness", "A"),
      ("ionally", "A"), ("isation", "A"), ("ishness", "A"), ("istical", "A"),
      ("iteness", "A"), ("iveness", "A"), ("ivistic", "A"), ("ivities", "A"),
      ("ization", "F"), ("izement", "A"), ("oidally", "A"), ("ousness", "A"),
      (* Length 6 *)
      ("aceous", "A"), ("acious", "B"), ("action", "G"), ("alness", "A"),
      ("ancial", "A"), ("ancies", "A"), ("ancing", "B"), ("ariser", "A"),
      ("arized", "A"), ("arizer", "A"), ("atable", "A"), ("ations", "B"),
      ("atives", "A"), ("eature", "Z"), ("efully", "A"), ("encies", "A"),
      ("encing", "A"), ("ential", "A"), ("enting", "C"), ("entist", "A"),
      ("eously", "A"), ("ialist", "A"), ("iality", "A"), ("ialize", "A"),
      ("ically", "A"), ("icance", "A"), ("icians", "A"), ("icists", "A"),
      ("ifully", "A"), ("ionals", "A"), ("ionate", "D"), ("ioning", "A"),
      ("ionist", "A"), ("iously", "A"), ("istics", "A"), ("izable", "E"),
      ("lessly", "A"), ("nesses", "A"), ("oidism", "A"),
      (* Length 5 *)
      ("acies", "A"), ("acity", "A"), ("aging", "B"), ("aical", "A"),
      ("alist", "A"), ("ality", "A"), ("alize", "A"), ("allic", "BB"),
      ("anced", "B"), ("ances", "B"), ("antic", "C"), ("arial", "A"),
      ("aries", "A"), ("arily", "A"), ("arity", "B"), ("arize", "A"),
      ("aroid", "A"), ("ately", "A"), ("ating", "I"), ("ation", "B"),
      ("ative", "A"), ("ators", "A"), ("atory", "A"), ("ature", "E"),
      ("early", "Y"), ("ehood", "A"), ("eless", "A"), ("elily", "A"),
      ("ement", "A"), ("enced", "A"), ("ences", "A"), ("eness", "E"),
      ("ening", "E"), ("ental", "A"), ("ented", "C"), ("ently", "A"),
      ("fully", "A"), ("ially", "A"), ("icant", "A"), ("ician", "A"),
      ("icide", "A"), ("icism", "A"), ("icist", "A"), ("icity", "A"),
      ("idine", "I"), ("iedly", "A"), ("ihood", "A"), ("inate", "A"),
      ("iness", "A"), ("ingly", "B"), ("inism", "J"), ("inity", "CC"),
      ("ional", "A"), ("ioned", "A"), ("ished", "A"), ("istic", "A"),
      ("ities", "A"), ("itous", "A"), ("ively", "A"), ("ivity", "A"),
      ("izers", "F"), ("izing", "F"), ("oidal", "A"), ("oides", "A"),
      ("otide", "A"), ("ously", "A"),
      (* Length 4 *)
      ("able", "A"), ("ably", "A"), ("ages", "B"), ("ally", "B"),
      ("ance", "B"), ("ancy", "B"), ("ants", "B"), ("aric", "A"),
      ("arly", "K"), ("ated", "I"), ("ates", "A"), ("atic", "B"),
      ("ator", "A"), ("ealy", "Y"), ("edly", "E"), ("eful", "A"),
      ("eity", "A"), ("ence", "A"), ("ency", "A"), ("ened", "E"),
      ("enly", "E"), ("eous", "A"), ("hood", "A"), ("ials", "A"),
      ("ians", "A"), ("ible", "A"), ("ibly", "A"), ("ical", "A"),
      ("ides", "L"), ("iers", "A"), ("iful", "A"), ("ines", "M"),
      ("ings", "N"), ("ions", "B"), ("ious", "A"), ("isms", "B"),
      ("ists", "A"), ("itic", "H"), ("ized", "F"), ("izer", "F"),
      ("less", "A"), ("lily", "A"), ("ness", "A"), ("ogen", "A"),
      ("ward", "A"), ("wise", "A"), ("ying", "B"), ("yish", "A"),
      (* Length 3 *)
      ("acy", "A"), ("age", "B"), ("aic", "A"), ("als", "BB"),
      ("ant", "B"), ("ars", "O"), ("ary", "F"), ("ata", "A"),
      ("ate", "A"), ("eal", "Y"), ("ear", "Y"), ("ely", "E"),
      ("ene", "E"), ("ent", "C"), ("ery", "E"), ("ese", "A"),
      ("ful", "A"), ("ial", "A"), ("ian", "A"), ("ics", "A"),
      ("ide", "L"), ("ied", "A"), ("ier", "A"), ("ies", "P"),
      ("ily", "A"), ("ine", "M"), ("ing", "N"), ("ion", "Q"),
      ("ish", "C"), ("ism", "B"), ("ist", "A"), ("ite", "AA"),
      ("ity", "A"), ("ium", "A"), ("ive", "A"), ("ize", "F"),
      ("oid", "A"), ("one", "R"), ("ous", "A"),
      (* Length 2 *)
      ("ae", "A"), ("al", "BB"), ("ar", "X"), ("as", "B"),
      ("ed", "E"), ("en", "F"), ("es", "E"), ("ia", "A"),
      ("ic", "A"), ("is", "A"), ("ly", "B"), ("on", "S"),
      ("or", "T"), ("um", "U"), ("us", "V"), ("yl", "R"),
      ("'s", "A"), ("s'", "A"),
      (* Length 1 *)
      ("a", "A"), ("e", "A"), ("i", "A"), ("o", "A"), ("s", "W"), ("y", "B")
    ]

    fun hasSuffix (s, suf) =
      let
        val ns = String.size s
        val nq = String.size suf
      in
        ns > nq andalso String.substring (s, ns - nq, nq) = suf
      end

    fun stripEnding w =
      let
        val nw = String.size w
        fun lp [] = w
          | lp ((suf, cond) :: rest) =
              let
                val ns = String.size suf
              in
                if nw - ns >= 2 andalso String.substring (w, nw - ns, ns) = suf then
                  let
                    val stem = String.substring (w, 0, nw - ns)
                  in
                    if checkCond (cond, stem) then stem else lp rest
                  end
                else lp rest
              end
      in
        lp endings
      end

    fun recode w =
      let
        val n = String.size w
        val w1 =
          if n >= 2 then
            let
              val c1 = String.sub (w, n - 1)
              val c2 = String.sub (w, n - 2)
            in
              if c1 = c2 andalso
                 (c1 = #"b" orelse c1 = #"d" orelse c1 = #"g" orelse c1 = #"l" orelse
                  c1 = #"m" orelse c1 = #"n" orelse c1 = #"p" orelse c1 = #"r" orelse
                  c1 = #"s" orelse c1 = #"t") then
                String.substring (w, 0, n - 1)
              else w
            end
          else w
        fun repl (s, suf, rep) =
          if hasSuffix (s, suf) then
            SOME (String.substring (s, 0, String.size s - String.size suf) ^ rep)
          else NONE
        fun chAtRev (s, k) =
          let val ns = String.size s
          in if ns > k then SOME (String.sub (s, ns - 1 - k)) else NONE end
      in
        case repl (w1, "iev", "ief") of SOME r => r
        | NONE => case repl (w1, "uct", "uc") of SOME r => r
        | NONE => case repl (w1, "umpt", "um") of SOME r => r
        | NONE => case repl (w1, "rpt", "rb") of SOME r => r
        | NONE => case repl (w1, "urs", "ur") of SOME r => r
        | NONE => case repl (w1, "istr", "ister") of SOME r => r
        | NONE => case repl (w1, "metr", "meter") of SOME r => r
        | NONE => case repl (w1, "olv", "olut") of SOME r => r
        | NONE =>
            if hasSuffix (w1, "ul") andalso
               not (chAtRev (w1, 2) = SOME #"a" orelse chAtRev (w1, 2) = SOME #"i" orelse chAtRev (w1, 2) = SOME #"o")
            then String.substring (w1, 0, String.size w1 - 2) ^ "l"
            else case repl (w1, "bex", "bic") of SOME r => r
        | NONE => case repl (w1, "dex", "dic") of SOME r => r
        | NONE => case repl (w1, "pex", "pic") of SOME r => r
        | NONE => case repl (w1, "tex", "tic") of SOME r => r
        | NONE => case repl (w1, "ax", "ac") of SOME r => r
        | NONE => case repl (w1, "ex", "ec") of SOME r => r
        | NONE => case repl (w1, "ix", "ic") of SOME r => r
        | NONE => case repl (w1, "lux", "luc") of SOME r => r
        | NONE => case repl (w1, "uad", "uas") of SOME r => r
        | NONE => case repl (w1, "vad", "vas") of SOME r => r
        | NONE => case repl (w1, "cid", "cis") of SOME r => r
        | NONE => case repl (w1, "lid", "lis") of SOME r => r
        | NONE => case repl (w1, "erid", "eris") of SOME r => r
        | NONE => case repl (w1, "pand", "pans") of SOME r => r
        | NONE =>
            if hasSuffix (w1, "end") andalso chAtRev (w1, 3) <> SOME #"s" then
              String.substring (w1, 0, String.size w1 - 3) ^ "ens"
            else case repl (w1, "ond", "ons") of SOME r => r
        | NONE => case repl (w1, "lud", "lus") of SOME r => r
        | NONE => case repl (w1, "rud", "rus") of SOME r => r
        | NONE =>
            if hasSuffix (w1, "her") andalso
               chAtRev (w1, 3) <> SOME #"p" andalso chAtRev (w1, 3) <> SOME #"t" then
              String.substring (w1, 0, String.size w1 - 3) ^ "hes"
            else case repl (w1, "mit", "mis") of SOME r => r
        | NONE =>
            if hasSuffix (w1, "ent") andalso chAtRev (w1, 3) <> SOME #"m" then
              String.substring (w1, 0, String.size w1 - 3) ^ "ens"
            else case repl (w1, "ert", "ers") of SOME r => r
        | NONE =>
            if hasSuffix (w1, "et") andalso chAtRev (w1, 2) <> SOME #"n" then
              String.substring (w1, 0, String.size w1 - 2) ^ "es"
            else case repl (w1, "yt", "ys") of SOME r => r
        | NONE => case repl (w1, "yz", "ys") of SOME r => r
        | NONE => w1
      end
  in
    fun lovins (raw : string) : string =
      let
        val w = toLowerAscii raw
      in
        if String.size w <= 2 then w
        else recode (stripEnding w)
      end
  end

  fun stem lang word =
    case lang of
      Arabic => StemmerSnowballWorld.arabic word
    | Armenian => StemmerSnowballWorld.armenian word
    | Basque => StemmerSnowballWorld.basque word
    | Catalan => StemmerSnowballRomance.catalan word
    | Danish => StemmerSnowballGermanic.danish word
    | Dutch => StemmerSnowballGermanic.dutch word
    | English => StemmerSnowballGermanic.english word
    | Esperanto => StemmerSnowballWorld.esperanto word
    | Estonian => StemmerSnowballSlavic.estonian word
    | Finnish => StemmerSnowballSlavic.finnish word
    | French => StemmerSnowballRomance.french word
    | German => StemmerSnowballGermanic.german word
    | Greek => StemmerSnowballWorld.greek word
    | Hindi => StemmerSnowballWorld.hindi word
    | Hungarian => StemmerSnowballSlavic.hungarian word
    | Indonesian => StemmerSnowballWorld.indonesian word
    | Irish => StemmerSnowballWorld.irish word
    | Italian => StemmerSnowballRomance.italian word
    | Lithuanian => StemmerSnowballSlavic.lithuanian word
    | Nepali => StemmerSnowballWorld.nepali word
    | Norwegian => StemmerSnowballGermanic.norwegian word
    | Portuguese => StemmerSnowballRomance.portuguese word
    | Romanian => StemmerSnowballRomance.romanian word
    | Russian => StemmerSnowballSlavic.russian word
    | Serbian => StemmerSnowballSlavic.serbian word
    | Spanish => StemmerSnowballRomance.spanish word
    | Swedish => StemmerSnowballGermanic.swedish word
    | Tamil => StemmerSnowballWorld.tamil word
    | Turkish => StemmerSnowballWorld.turkish word
    | Yiddish => StemmerSnowballGermanic.yiddish word
    | Porter1 => StemmerSnowballGermanic.porter word
    | Lancaster => lancaster word
    | Lovins => lovins word

  fun stemWords lang words = List.map (stem lang) words
end
