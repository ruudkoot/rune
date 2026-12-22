(* Standalone Rune-only example: Multilingual Language Identification,
   Snowball Stemming, Pure-SML Hunspell, SymSpell/BK-Tree & Double Metaphone. *)
structure MultilingualStemLangSpellExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("multilingual_stem_lang_spell failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun runLangDetect () : unit =
    let
      (* 16 languages across Latin, Cyrillic, Greek, Arabic, Hebrew, Devanagari,
         Bengali, Tamil, Thai, Hangul, Japanese, and Han scripts *)
      val samples : (string * string * string) list = [
        ("en", "Latn", "This pure Standard ML library performs reliable multilingual language identification."),
        ("fr", "Latn", "Les \195\169tudiants pr\195\169parent leurs examens dans la grande biblioth\195\168que universitaire."),
        ("de", "Latn", "Der neue Schnellzug f\195\164hrt morgen fr\195\188h um acht Uhr vom Hauptbahnhof ab."),
        ("es", "Latn", "El presidente anunci\195\179 nuevas medidas econ\195\179micas para mejorar la educaci\195\179n p\195\186blica."),
        ("nl", "Latn", "De intercity naar Amsterdam vertrekt over tien minuten vanaf spoor vier."),
        ("ru", "Cyrl", "\208\151\208\176\208\178\209\130\209\128\208\176 \209\131\209\130\209\128\208\190\208\188 \208\188\209\139 \208\191\208\190\208\181\208\180\208\181\208\188 \208\189\208\176 \208\191\208\190\208\181\208\183\208\180\208\181 \208\178 \209\129\208\190\209\129\208\181\208\180\208\189\208\184\208\185 \208\179\208\190\209\128\208\190\208\180 \208\189\208\176 \208\186\208\190\208\189\209\132\208\181\209\128\208\181\208\189\209\134\208\184\209\142."),
        ("el", "Grek", "\206\145\207\141\207\129\206\185\206\191 \207\132\206\191 \207\128\207\129\207\137\206\175 \206\184\206\177 \207\128\206\172\206\188\206\181 \207\131\207\132\206\183\206\189 \207\128\206\177\207\129\206\177\206\187\206\175\206\177 \206\188\206\181 \207\132\206\191\207\133\207\130 \207\134\206\175\206\187\206\191\207\133\207\130 \206\188\206\177\207\130."),
        ("ar", "Arab", "\216\179\217\136\217\129 \217\134\216\176\217\135\216\168 \216\186\216\175\216\167 \216\181\216\168\216\167\216\173\216\167 \216\165\217\132\217\137 \216\167\217\132\217\133\217\131\216\170\216\168\216\169 \217\132\217\130\216\177\216\167\216\161\216\169 \216\167\217\132\217\131\216\170\216\168 \216\167\217\132\216\185\217\132\217\133\217\138\216\169."),
        ("he", "Hebr", "\215\158\215\151\215\168 \215\145\215\145\215\149\215\167\215\168 \215\160\215\156\215\154 \215\153\215\151\215\147 \215\162\215\157 \215\148\215\151\215\145\215\168\215\153\215\157 \215\156\215\161\215\164\215\168\215\153\215\153\215\148 \215\148\215\146\215\147\215\149\215\156\215\148 \215\145\215\162\215\153\215\168."),
        ("hi", "Deva", "\224\164\149\224\164\178 \224\164\184\224\165\129\224\164\172\224\164\185 \224\164\185\224\164\174 \224\164\133\224\164\170\224\164\168\224\165\135 \224\164\166\224\165\139\224\164\184\224\165\141\224\164\164\224\165\139\224\164\130 \224\164\149\224\165\135 \224\164\184\224\164\190\224\164\165 \224\164\170\224\165\129\224\164\184\224\165\141\224\164\164\224\164\149\224\164\190\224\164\178\224\164\175 \224\164\156\224\164\190\224\164\143\224\164\130\224\164\151\224\165\135\224\165\164"),
        ("bn", "Beng", "\224\166\134\224\166\151\224\166\190\224\166\174\224\167\128\224\166\149\224\166\190\224\166\178 \224\166\184\224\166\149\224\166\190\224\166\178\224\167\135 \224\166\134\224\166\174\224\166\176\224\166\190 \224\166\172\224\166\168\224\167\141\224\166\167\224\167\129\224\166\166\224\167\135\224\166\176 \224\166\184\224\166\190\224\166\165\224\167\135 \224\166\168\224\166\164\224\167\129\224\166\168 \224\166\151\224\167\141\224\166\176\224\166\168\224\167\141\224\166\165\224\166\190\224\166\151\224\166\190\224\166\176\224\167\135 \224\166\175\224\166\190\224\166\172\224\165\164"),
        ("ta", "Taml", "\224\174\168\224\174\190\224\174\179\224\175\136 \224\174\149\224\174\190\224\174\178\224\175\136 \224\174\168\224\174\190\224\174\153\224\175\141\224\174\149\224\174\179\224\175\141 \224\174\168\224\174\163\224\175\141\224\174\170\224\174\176\224\175\141\224\174\149\224\174\179\224\175\129\224\174\159\224\174\169\224\175\141 \224\174\170\224\175\129\224\174\164\224\174\191\224\174\175 \224\174\168\224\175\130\224\174\178\224\174\149\224\174\164\224\175\141\224\174\164\224\174\191\224\174\177\224\175\141\224\174\149\224\175\129\224\174\170\224\175\141."),
        ("th", "Thai", "\224\184\158\224\184\163\224\184\184\224\185\136\224\184\135\224\184\153\224\184\181\224\185\137\224\185\128\224\184\138\224\185\137\224\184\178\224\185\128\224\184\163\224\184\178\224\184\136\224\184\176\224\185\132\224\184\155\224\184\171\224\185\137\224\184\173\224\184\135\224\184\170\224\184\161\224\184\184\224\184\148\224\184\129\224\184\177\224\184\154\224\185\128\224\184\158\224\184\183\224\185\136\224\184\173\224\184\153\224\185\134."),
        ("ko", "Hang", "\235\130\180\236\157\188 \236\149\132\236\185\168\236\151\144 \236\154\176\235\166\172\235\138\148 \236\185\156\234\181\172\235\147\164\234\179\188 \237\149\168\234\187\152 \235\143\132\236\132\156\234\180\128\236\151\144 \234\176\128\236\132\156 \236\177\133\236\157\132 \236\157\189\236\157\132 \234\178\131\236\158\133\235\139\136\235\139\164."),
        ("ja", "Jpan", "\230\152\142\230\151\165\227\129\174\230\156\157\227\128\129\231\167\129\227\129\159\227\129\161\227\129\175\229\143\139\233\129\148\227\129\168\228\184\128\231\183\146\227\129\171\229\155\179\230\155\184\233\164\168\227\129\184\232\161\140\227\129\163\227\129\166\230\150\176\227\129\151\227\129\132\230\156\172\227\130\146\232\170\173\227\129\191\227\129\190\227\129\153\227\128\130"),
        ("zh", "Hani", "\230\152\142\229\164\169\230\151\169\228\184\138\230\136\145\228\187\172\229\176\134\229\146\140\230\156\139\229\143\139\228\187\172\228\184\128\232\181\183\229\142\187\229\155\190\228\185\166\233\166\134\233\152\133\232\175\187\230\150\176\231\154\132\231\167\145\229\173\166\228\185\166\231\177\141\227\128\130")
      ]
      val () =
        List.app (fn (expIso, expScript, text) =>
          case LangDetect.detect LangDetect.defaultDetector text of
            NONE => need (false, "LangDetect returned NONE for " ^ expIso)
          | SOME pred =>
              need (#iso639_1 pred = expIso andalso #script pred = expScript,
                    "Expected " ^ expIso ^ "/" ^ expScript ^ " got " ^ #iso639_1 pred ^ "/" ^ #script pred))
          samples
      val mixed = "Hello world, this is written in English. Les \195\169tudiants pr\195\169parent leurs examens en fran\195\167ais."
      val segs = LangDetect.detectSegments LangDetect.defaultDetector {windowChars = 35} mixed
      val topEn = LangDetect.detectTopK LangDetect.defaultDetector 3 (#3 (List.hd samples))
      val () = need (List.length segs >= 2, "Expected >= 2 language segments in mixed text")
      val () = need (not (List.null topEn), "detectTopK returned empty")
    in
      print ("  LangDetect: verified " ^ Int.toString (List.length samples)
             ^ " languages/scripts (total supported=" ^ Int.toString (List.length (LangDetect.supportedLanguages LangDetect.defaultDetector))
             ^ "), mixed segments=" ^ Int.toString (List.length segs)
             ^ ", top1=" ^ #iso639_1 (List.hd topEn) ^ " (" ^ fmt2 (#confidence (List.hd topEn)) ^ ")\n")
    end

  fun runSnowballStemmers () : unit =
    let
      val pairs : (string * Stemmer.language * string * string) list = [
        ("en", Stemmer.English, "generously", "generous"),
        ("fr", Stemmer.French, "continuellement", "continuel"),
        ("de", Stemmer.German, "gro\195\159", "gross"),
        ("es", Stemmer.Spanish, "comiendo", "com"),
        ("nl", Stemmer.Dutch, "lichamen", "licham"),
        ("ru", Stemmer.Russian, "\208\191\208\187\208\176\209\130\208\184\208\187\208\176", "\208\191\208\187\208\176\209\130"),
        ("el", Stemmer.Greek, "\206\177\206\189\206\184\207\129\207\142\207\128\206\191\207\133\207\130", "\206\177\206\189\206\184\207\129\207\137\207\128"),
        ("ar", Stemmer.Arabic, "\216\167\217\132\217\131\216\170\216\167\216\168", "\217\131\216\170\216\167\216\168"),
        ("hi", Stemmer.Hindi, "\224\164\178\224\164\161\224\164\188\224\164\149\224\164\191\224\164\175\224\165\139\224\164\130", "\224\164\178\224\164\161\224\164\188\224\164\149"),
        ("ta", Stemmer.Tamil, "\224\174\174\224\174\176\224\174\153\224\175\141\224\174\149\224\174\179\224\175\141", "\224\174\174\224\174\176\224\174\153\224\175\141")
      ]
      val () =
        List.app (fn (tag, lang, word, expected) =>
          let
            val byBcp = Stemmer.fromBcp47 tag
            val got = Stemmer.stem lang word
          in
            need (byBcp = SOME lang, "fromBcp47 failed for " ^ tag);
            need (got = expected, "Stemmer(" ^ tag ^ ", " ^ word ^ ") expected " ^ expected ^ " got " ^ got)
          end) pairs
      val enClassic = (
        Stemmer.stem Stemmer.Porter1 "connections",
        Stemmer.stem Stemmer.Lancaster "maximum",
        Stemmer.stem Stemmer.Lovins "absorption"
      )
      val () = need (#1 enClassic = "connect" andalso String.size (#2 enClassic) > 0 andalso String.size (#3 enClassic) > 0,
                     "Classical English stemmers failed")
    in
      print ("  Stemmer: " ^ Int.toString (List.length Stemmer.allLanguages)
             ^ " algorithms available, verified 10 Snowball languages + Porter1/Lancaster/Lovins\n")
    end

  fun runHunspellSymSpellAndPhonetics () : unit =
    let
      val aff =
        "SET UTF-8\n" ^
        "TRY esianrtolcdugmphbyfvkwzESIANRTOLCDUGMPHBYFVKWZ'\n" ^
        "REP 2\nREP ph f\nREP f ph\n" ^
        "PFX U Y 1\nPFX U 0 un .\n" ^
        "SFX S Y 1\nSFX S 0 s .\n" ^
        "SFX G Y 2\nSFX G 0 ing [^e]\nSFX G e ing e\n"
      val dic =
        "5\n" ^
        "happy/U\n" ^
        "play/SG\n" ^
        "create/SG\n" ^
        "phone/S\n" ^
        "knight/S\n"
      val hdict = Hunspell.loadStrings {limits = NlpLimits.strict, aff = aff, dic = dic}
      val () = need (Hunspell.check hdict "unhappy", "Hunspell PFX failed")
      val () = need (Hunspell.check hdict "creating", "Hunspell SFX strip failed")
      val () = need (not (Hunspell.check hdict "fone"), "Misspelled 'fone' unexpectedly valid")
      val hunSugs = Hunspell.suggest hdict {maxSuggestions = 5} "fone"
      val () = need (List.exists (fn s => s = "phone") hunSugs, "Hunspell REP suggest missed 'phone'")
      val stems = Hunspell.stem hdict "creating"
      val analyses = Hunspell.analyze hdict "unhappy"
      val inflected = Hunspell.generate hdict ("knight", "plays")
      val () = need (stems = ["create"], "Hunspell stem mismatch")
      val () = need (not (List.null analyses), "Hunspell analyze returned empty")
      val () = need (inflected = ["knights"], "Hunspell generate mismatch")

      (* SymSpell + BK-tree + unified Spellcheck.checkDoc *)
      val sym = Spellcheck.buildSymSpell {maxEditDistance = 2, prefixLength = 7}
        [("algorithm", 500), ("logarithm", 300), ("language", 400), ("processing", 450)]
      val symHits = Spellcheck.lookupSymSpell sym {maxEditDistance = 2, maxSuggestions = 3} "algoritm"
      val () = need (not (List.null symHits) andalso #term (List.hd symHits) = "algorithm",
                     "SymSpell lookup missed 'algorithm'")

      val bk = Spellcheck.buildBkTree Spellcheck.DamerauLevenshtein ["smith", "knight", "write", "right"]
      val bkHits = Spellcheck.lookupBkTree bk {maxDistance = 2, maxSuggestions = 3} "knihgt"
      val () = need (not (List.null bkHits) andalso #term (List.hd bkHits) = "knight",
                     "BK-tree Damerau-Levenshtein missed 'knight'")

      val checker = Spellcheck.addUserWords ["rune", "is"] (Spellcheck.fromHunspell hdict)
      val diags = Spellcheck.checkDoc checker {maxSuggestions = 3} (NlpDoc.empty "Rune is creating fone.")
      val () = need (List.length diags = 1 andalso #token (List.hd diags) = "fone",
                     "Spellcheck.checkDoc expected diagnostic for 'fone'")

      (* Double Metaphone + Damerau-Levenshtein *)
      val dmSmith = NlpSimilarity.doubleMetaphone "Smith"
      val dmSchmidt = NlpSimilarity.doubleMetaphone "Schmidt"
      val dlDist = NlpSimilarity.damerauLevenshtein ("ca", "abc")
      val () = need (dmSmith = ("SM0", "XMT") andalso dmSchmidt = ("XMT", "SMT"),
                     "DoubleMetaphone mismatch")
      val () = need (dlDist = 2, "Damerau-Levenshtein('ca', 'abc') should be 2")
    in
      print ("  Spellcheck & Phonetics: Hunspell stems=" ^ String.concatWith "," stems
             ^ ", SymSpell top=" ^ #term (List.hd symHits)
             ^ ", DoubleMetaphone(Smith)=(" ^ #1 dmSmith ^ "," ^ #2 dmSmith ^ ")\n")
    end

  fun main () : unit =
    let
      val () = print "nlp/multilingual_stem_lang_spell:\n"
      val () = runLangDetect ()
      val () = runSnowballStemmers ()
      val () = runHunspellSymSpellAndPhonetics ()
    in
      print "PASS nlp/multilingual_stem_lang_spell\n"
    end
end

val () = MultilingualStemLangSpellExample.main ()
