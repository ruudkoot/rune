(* Phoneme inventories, distinctive articulatory features, IPA/ARPAbet/X-SAMPA
   conversions, and Maximal-Onset syllabification.

   Implements: SPEECH_PHONEME *)
structure SpeechPhoneme :> SPEECH_PHONEME =
struct
  datatype stress = Unstressed | Primary | Secondary

  datatype manner =
      Vowel
    | Stop
    | Nasal
    | Fricative
    | Affricate
    | Approximant
    | LateralApproximant
    | Tap
    | Trill
    | Silence

  datatype place =
      Bilabial | Labiodental | Dental | Alveolar | Postalveolar
    | Retroflex | Palatal | Velar | Uvular | Pharyngeal | Glottal
    | Front | Central | Back | UnknownPlace

  datatype height =
      High | NearHigh | HighMid | Mid | LowMid | NearLow | Low | NotVowel

  type features = {
    voiced : bool,
    sonorant : bool,
    consonantal : bool,
    syllabic : bool,
    continuant : bool,
    nasal : bool,
    strident : bool,
    rounded : bool,
    tense : bool,
    manner : manner,
    place : place,
    height : height
  }

  type phoneme = {
    ipa : string,
    arpa : string option,
    xsampa : string,
    stress : stress,
    features : features
  }

  type syllable = {
    onset : phoneme list,
    nucleus : phoneme list,
    coda : phoneme list,
    stress : stress
  }

  fun failPhoneme msg = SpeechError.fail (SpeechError.Phoneme, msg)

  fun mkVowel (ipa, arpa, xs, place, height, rounded, tense, defaultStress) : phoneme =
    {
      ipa = ipa,
      arpa = arpa,
      xsampa = xs,
      stress = defaultStress,
      features = {
        voiced = true,
        sonorant = true,
        consonantal = false,
        syllabic = true,
        continuant = true,
        nasal = false,
        strident = false,
        rounded = rounded,
        tense = tense,
        manner = Vowel,
        place = place,
        height = height
      }
    }

  fun mkCons (ipa, arpa, xs, manner, place, voiced, sonorant, continuant, nasal, strident, rounded) : phoneme =
    {
      ipa = ipa,
      arpa = arpa,
      xsampa = xs,
      stress = Unstressed,
      features = {
        voiced = voiced,
        sonorant = sonorant,
        consonantal = manner <> Approximant orelse place = Alveolar,
        syllabic = false,
        continuant = continuant,
        nasal = nasal,
        strident = strident,
        rounded = rounded,
        tense = not voiced,
        manner = manner,
        place = place,
        height = NotVowel
      }
    }

  val silPhoneme : phoneme =
    {
      ipa = "_",
      arpa = SOME "SIL",
      xsampa = "_",
      stress = Unstressed,
      features = {
        voiced = false,
        sonorant = false,
        consonantal = false,
        syllabic = false,
        continuant = false,
        nasal = false,
        strident = false,
        rounded = false,
        tense = false,
        manner = Silence,
        place = UnknownPlace,
        height = NotVowel
      }
    }

  (* 56-phoneme canonical inventory (100% 7-bit ASCII via UTF-8 decimal escapes). *)
  val inventory : phoneme list = [
    (* English + Cross-linguistic Vowels & Diphthongs *)
    mkVowel ("i", SOME "IY", "i", Front, High, false, true, Unstressed),
    mkVowel ("\201\170", SOME "IH", "I", Front, NearHigh, false, false, Unstressed),
    mkVowel ("e\201\170", SOME "EY", "eI", Front, HighMid, false, true, Unstressed),
    mkVowel ("e", NONE, "e", Front, HighMid, false, true, Unstressed),
    mkVowel ("\201\155", SOME "EH", "E", Front, LowMid, false, false, Unstressed),
    mkVowel ("\195\166", SOME "AE", "{", Front, NearLow, false, false, Unstressed),
    mkVowel ("\201\145", SOME "AA", "A", Back, Low, false, true, Unstressed),
    mkVowel ("a", NONE, "a", Front, Low, false, true, Unstressed),
    mkVowel ("\201\146", NONE, "Q", Back, Low, true, false, Unstressed),
    mkVowel ("\201\148", SOME "AO", "O", Back, LowMid, true, true, Unstressed),
    mkVowel ("o\202\138", SOME "OW", "oU", Back, HighMid, true, true, Unstressed),
    mkVowel ("o", NONE, "o", Back, HighMid, true, true, Unstressed),
    mkVowel ("\202\138", SOME "UH", "U", Back, NearHigh, true, false, Unstressed),
    mkVowel ("u", SOME "UW", "u", Back, High, true, true, Unstressed),
    mkVowel ("\202\140", SOME "AH", "V", Central, LowMid, false, false, Primary),
    mkVowel ("\201\153", SOME "AH", "@", Central, Mid, false, false, Unstressed),
    mkVowel ("\201\157", SOME "ER", "3`", Central, Mid, false, true, Primary),
    mkVowel ("\201\154", SOME "ER", "@`", Central, Mid, false, false, Unstressed),
    mkVowel ("\201\156", NONE, "3", Central, LowMid, false, false, Unstressed),
    mkVowel ("a\201\170", SOME "AY", "aI", Central, Low, false, true, Unstressed),
    mkVowel ("a\202\138", SOME "AW", "aU", Central, Low, true, true, Unstressed),
    mkVowel ("\201\148\201\170", SOME "OY", "OI", Back, LowMid, true, true, Unstressed),
    mkVowel ("y", NONE, "y", Front, High, true, true, Unstressed),
    mkVowel ("\195\184", NONE, "2", Front, HighMid, true, true, Unstressed),
    mkVowel ("\197\147", NONE, "9", Front, LowMid, true, false, Unstressed),
    mkVowel ("\201\168", NONE, "1", Central, High, false, false, Unstressed),
    mkVowel ("\201\175", NONE, "M", Back, High, false, true, Unstressed),

    (* Stops *)
    mkCons ("p", SOME "P", "p", Stop, Bilabial, false, false, false, false, false, false),
    mkCons ("b", SOME "B", "b", Stop, Bilabial, true, false, false, false, false, false),
    mkCons ("t", SOME "T", "t", Stop, Alveolar, false, false, false, false, false, false),
    mkCons ("d", SOME "D", "d", Stop, Alveolar, true, false, false, false, false, false),
    mkCons ("k", SOME "K", "k", Stop, Velar, false, false, false, false, false, false),
    mkCons ("\201\161", SOME "G", "g", Stop, Velar, true, false, false, false, false, false),
    mkCons ("\202\148", NONE, "?", Stop, Glottal, false, false, false, false, false, false),

    (* Affricates *)
    mkCons ("t\202\131", SOME "CH", "tS", Affricate, Postalveolar, false, false, false, false, true, false),
    mkCons ("d\202\146", SOME "JH", "dZ", Affricate, Postalveolar, true, false, false, false, true, false),

    (* Fricatives *)
    mkCons ("f", SOME "F", "f", Fricative, Labiodental, false, false, true, false, false, false),
    mkCons ("v", SOME "V", "v", Fricative, Labiodental, true, false, true, false, false, false),
    mkCons ("\206\184", SOME "TH", "T", Fricative, Dental, false, false, true, false, false, false),
    mkCons ("\195\176", SOME "DH", "D", Fricative, Dental, true, false, true, false, false, false),
    mkCons ("s", SOME "S", "s", Fricative, Alveolar, false, false, true, false, true, false),
    mkCons ("z", SOME "Z", "z", Fricative, Alveolar, true, false, true, false, true, false),
    mkCons ("\202\131", SOME "SH", "S", Fricative, Postalveolar, false, false, true, false, true, false),
    mkCons ("\202\146", SOME "ZH", "Z", Fricative, Postalveolar, true, false, true, false, true, false),
    mkCons ("\195\167", NONE, "C", Fricative, Palatal, false, false, true, false, false, false),
    mkCons ("x", NONE, "x", Fricative, Velar, false, false, true, false, false, false),
    mkCons ("\201\163", NONE, "G", Fricative, Velar, true, false, true, false, false, false),
    mkCons ("\202\129", NONE, "R", Fricative, Uvular, true, false, true, false, false, false),
    mkCons ("h", SOME "HH", "h", Fricative, Glottal, false, false, true, false, false, false),

    (* Nasals *)
    mkCons ("m", SOME "M", "m", Nasal, Bilabial, true, true, false, true, false, false),
    mkCons ("n", SOME "N", "n", Nasal, Alveolar, true, true, false, true, false, false),
    mkCons ("\201\178", NONE, "J", Nasal, Palatal, true, true, false, true, false, false),
    mkCons ("\201\139", SOME "NG", "N", Nasal, Velar, true, true, false, true, false, false),

    (* Approximants, Laterals, Taps & Trills *)
    mkCons ("w", SOME "W", "w", Approximant, Bilabial, true, true, true, false, false, true),
    mkCons ("\201\185", SOME "R", "r\\", Approximant, Alveolar, true, true, true, false, false, false),
    mkCons ("j", SOME "Y", "j", Approximant, Palatal, true, true, true, false, false, false),
    mkCons ("l", SOME "L", "l", LateralApproximant, Alveolar, true, true, true, false, false, false),
    mkCons ("\201\190", NONE, "4", Tap, Alveolar, true, true, false, false, false, false),
    mkCons ("r", NONE, "r", Trill, Alveolar, true, true, true, false, false, false),

    (* Silence *)
    silPhoneme
  ]

  fun withStress (st : stress) (p : phoneme) : phoneme =
    {
      ipa = #ipa p,
      arpa = #arpa p,
      xsampa = #xsampa p,
      stress = st,
      features = #features p
    }

  val ipaMap : phoneme StringMap.map =
    let
      val base =
        List.foldl (fn (p, m) => StringMap.insert (m, #ipa p, p)) StringMap.empty inventory
      val m1 = StringMap.insert (base, "g", valOf (StringMap.find (base, "\201\161")))
      val m2 = StringMap.insert (m1, "i\203\144", valOf (StringMap.find (base, "i")))
      val m3 = StringMap.insert (m2, "u\203\144", valOf (StringMap.find (base, "u")))
      val m4 = StringMap.insert (m3, "\201\145\203\144", valOf (StringMap.find (base, "\201\145")))
      val m5 = StringMap.insert (m4, "\201\148\203\144", valOf (StringMap.find (base, "\201\148")))
      val m6 = StringMap.insert (m5, "\201\156\203\144", valOf (StringMap.find (base, "\201\156")))
      val m7 = StringMap.insert (m6, "\201\156\201\185", valOf (StringMap.find (base, "\201\157")))
      val m8 = StringMap.insert (m7, "\201\153\201\185", valOf (StringMap.find (base, "\201\154")))
      val m9 = StringMap.insert (m8, "t\202\131", valOf (StringMap.find (base, "t\202\131")))
    in
      m9
    end

  val xsampaMap : phoneme StringMap.map =
    let
      val base =
        List.foldl (fn (p, m) => StringMap.insert (m, #xsampa p, p)) StringMap.empty inventory
      val m1 = StringMap.insert (base, "i:", valOf (StringMap.find (base, "i")))
      val m2 = StringMap.insert (m1, "u:", valOf (StringMap.find (base, "u")))
      val m3 = StringMap.insert (m2, "A:", valOf (StringMap.find (base, "A")))
      val m4 = StringMap.insert (m3, "O:", valOf (StringMap.find (base, "O")))
      val m5 = StringMap.insert (m4, "3:", valOf (StringMap.find (base, "3")))
      val m6 = StringMap.insert (m5, "3`", valOf (StringMap.find (base, "3`")))
      val m7 = StringMap.insert (m6, "@`", valOf (StringMap.find (base, "@`")))
    in
      m7
    end

  val arpaMap : phoneme StringMap.map =
    let
      val m =
        List.foldl (fn (p, m) =>
          case #arpa p of
            NONE => m
          | SOME a =>
              if a = "AH" orelse a = "ER" then m
              else StringMap.insert (m, a, p))
          StringMap.empty inventory
      val ahStressed = valOf (StringMap.find (ipaMap, "\202\140"))
      val ahUnstressed = valOf (StringMap.find (ipaMap, "\201\153"))
      val erStressed = valOf (StringMap.find (ipaMap, "\201\157"))
      val erUnstressed = valOf (StringMap.find (ipaMap, "\201\154"))
      val m1 = StringMap.insert (m, "AH", ahStressed)
      val m2 = StringMap.insert (m1, "AH0", withStress Unstressed ahUnstressed)
      val m3 = StringMap.insert (m2, "AH1", withStress Primary ahStressed)
      val m4 = StringMap.insert (m3, "AH2", withStress Secondary ahStressed)
      val m5 = StringMap.insert (m4, "ER", erStressed)
      val m6 = StringMap.insert (m5, "ER0", withStress Unstressed erUnstressed)
      val m7 = StringMap.insert (m6, "ER1", withStress Primary erStressed)
      val m8 = StringMap.insert (m7, "ER2", withStress Secondary erStressed)
    in
      m8
    end

  fun ipaInventory () = inventory

  fun stripDiacritics (s : string, stAcc : stress) : string * stress =
    let
      val n = String.size s
      fun trimLeft (i, st) =
        if i >= n then (i, st)
        else if i + 2 <= n andalso String.sub (s, i) = #"\203" andalso String.sub (s, i + 1) = #"\136" then
          trimLeft (i + 2, Primary)
        else if i + 2 <= n andalso String.sub (s, i) = #"\203" andalso String.sub (s, i + 1) = #"\140" then
          trimLeft (i + 2, Secondary)
        else (i, st)
      val (i0, st) = trimLeft (0, stAcc)
      val sub = String.extract (s, i0, NONE)
      val subClean =
        if String.isSuffix "\203\144" sub then
          String.substring (sub, 0, String.size sub - 2)
        else sub
    in
      (subClean, st)
    end

  fun lookupIpa (sym : string) : phoneme option =
    case StringMap.find (ipaMap, sym) of
      SOME p => SOME p
    | NONE =>
        let
          val (clean, st) = stripDiacritics (sym, Unstressed)
        in
          case StringMap.find (ipaMap, clean) of
            NONE => NONE
          | SOME p =>
              if sym <> clean andalso st <> Unstressed then SOME (withStress st p)
              else SOME p
        end

  fun lookupArpa (sym : string) : phoneme option =
    let
      val upper = String.map Char.toUpper (String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode sym)))
    in
      case StringMap.find (arpaMap, upper) of
        SOME p => SOME p
      | NONE =>
          let
            val n = String.size upper
          in
            if n >= 2 then
              let
                val last = String.sub (upper, n - 1)
                val stem = String.substring (upper, 0, n - 1)
              in
                case last of
                  #"0" => Option.map (withStress Unstressed) (StringMap.find (arpaMap, stem))
                | #"1" => Option.map (withStress Primary) (StringMap.find (arpaMap, stem))
                | #"2" => Option.map (withStress Secondary) (StringMap.find (arpaMap, stem))
                | _ => NONE
              end
            else NONE
          end
    end

  fun lookupXsampa (sym : string) : phoneme option =
    StringMap.find (xsampaMap, sym)

  val ipaEntriesDesc : (string * phoneme) list =
    let
      val ks = StringMap.foldli (fn (k, p, acc) => (k, p) :: acc) [] ipaMap
    in
      ListSort.sort (fn ((a, _), (b, _)) => Int.compare (String.size b, String.size a)) ks
    end

  val xsampaEntriesDesc : (string * phoneme) list =
    let
      val ks = StringMap.foldli (fn (k, p, acc) => (k, p) :: acc) [] xsampaMap
    in
      ListSort.sort (fn ((a, _), (b, _)) => Int.compare (String.size b, String.size a)) ks
    end

  fun prefixMatchAt (s : string, n : int, i : int, k : string) : bool =
    let
      val kl = String.size k
      fun cmp j =
        if j >= kl then true
        else String.sub (s, i + j) = String.sub (k, j) andalso cmp (j + 1)
    in
      i + kl <= n andalso cmp 0
    end

  fun isIgnorableSep (c : char) : bool =
    Char.isSpace c orelse c = #"." orelse c = #"-" orelse c = #"/" orelse c = #"|"

  fun parseIpa (s : string) : phoneme list =
    let
      val n = String.size s
      fun matchAt (i : int, entries : (string * phoneme) list) : (string * phoneme) option =
        case entries of
          [] => NONE
        | (k, p) :: rest =>
            if prefixMatchAt (s, n, i, k) then SOME (k, p)
            else matchAt (i, rest)

      fun loop (i : int, pendingStress : stress option, acc : phoneme list) : phoneme list =
        if i >= n then List.rev acc
        else
          let val c = String.sub (s, i)
          in
            if isIgnorableSep c then
              loop (i + 1, NONE, acc)
            else if c = #"\203" andalso i + 2 <= n andalso String.sub (s, i + 1) = #"\136" then
              loop (i + 2, SOME Primary, acc)
            else if c = #"\203" andalso i + 2 <= n andalso String.sub (s, i + 1) = #"\140" then
              loop (i + 2, SOME Secondary, acc)
            else if c = #"\203" andalso i + 2 <= n andalso String.sub (s, i + 1) = #"\144" then
              (* Length diacritic on previous phoneme; skip gracefully. *)
              loop (i + 2, pendingStress, acc)
            else if c = #"\202" andalso i + 2 <= n andalso String.sub (s, i + 1) = #"\176" then
              (* Aspiration diacritic; skip gracefully. *)
              loop (i + 2, pendingStress, acc)
            else
              case matchAt (i, ipaEntriesDesc) of
                SOME (k, p) =>
                  let
                    val isVowel = #syllabic (#features p)
                    val (p', nextPending) =
                      case (pendingStress, isVowel) of
                        (SOME st, true) => (withStress st p, NONE)
                      | (SOME st, false) => (p, SOME st)
                      | (NONE, _) => (p, NONE)
                  in
                    loop (i + String.size k, nextPending, p' :: acc)
                  end
              | NONE =>
                  let
                    val (_, len) = Utf8.next (s, i)
                    val bad = String.substring (s, i, len)
                  in
                    failPhoneme ("unrecognized IPA symbol \"" ^ bad ^ "\" at byte " ^ Int.toString i)
                  end
          end
    in
      loop (0, NONE, [])
    end

  fun parseArpa (syms : string list) : phoneme list =
    List.map (fn sym =>
      case lookupArpa sym of
        SOME p => p
      | NONE => failPhoneme ("unrecognized ARPAbet symbol \"" ^ sym ^ "\"")) syms

  fun parseArpaString (s : string) : phoneme list =
    parseArpa (String.tokens Char.isSpace s)

  fun parseXsampa (s : string) : phoneme list =
    let
      val n = String.size s
      fun matchAt (i : int, entries : (string * phoneme) list) : (string * phoneme) option =
        case entries of
          [] => NONE
        | (k, p) :: rest =>
            if prefixMatchAt (s, n, i, k) then SOME (k, p)
            else matchAt (i, rest)

      fun loop (i : int, pendingStress : stress option, acc : phoneme list) : phoneme list =
        if i >= n then List.rev acc
        else
          let val c = String.sub (s, i)
          in
            if isIgnorableSep c then
              loop (i + 1, NONE, acc)
            else if c = #"\"" then
              loop (i + 1, SOME Primary, acc)
            else if c = #"%" then
              loop (i + 1, SOME Secondary, acc)
            else if c = #":" then
              loop (i + 1, pendingStress, acc)
            else
              case matchAt (i, xsampaEntriesDesc) of
                SOME (k, p) =>
                  let
                    val isVowel = #syllabic (#features p)
                    val (p', nextPending) =
                      case (pendingStress, isVowel) of
                        (SOME st, true) => (withStress st p, NONE)
                      | (SOME st, false) => (p, SOME st)
                      | (NONE, _) => (p, NONE)
                  in
                    loop (i + String.size k, nextPending, p' :: acc)
                  end
              | NONE =>
                  failPhoneme ("unrecognized X-SAMPA symbol \"" ^ String.str c ^ "\" at byte " ^ Int.toString i)
          end
    in
      loop (0, NONE, [])
    end

  fun stressPrefixIpa (st : stress) : string =
    case st of
      Unstressed => ""
    | Primary => "\203\136"
    | Secondary => "\203\140"

  fun stressPrefixXsampa (st : stress) : string =
    case st of
      Unstressed => ""
    | Primary => "\""
    | Secondary => "%"

  fun toIpaString (ps : phoneme list) : string =
    String.concat (List.map (fn p =>
      if #syllabic (#features p) then stressPrefixIpa (#stress p) ^ #ipa p
      else #ipa p) ps)

  fun toXsampaString (ps : phoneme list) : string =
    String.concat (List.map (fn p =>
      if #syllabic (#features p) then stressPrefixXsampa (#stress p) ^ #xsampa p
      else #xsampa p) ps)

  fun toArpaList (ps : phoneme list) : string list =
    List.map (fn p =>
      case #arpa p of
        NONE => failPhoneme ("phoneme \"" ^ #ipa p ^ "\" has no ARPAbet representation")
      | SOME base =>
          if #syllabic (#features p) then
            let
              val digit =
                case #stress p of
                  Unstressed => "0"
                | Primary => "1"
                | Secondary => "2"
            in
              base ^ digit
            end
          else base) ps

  fun toArpaString (ps : phoneme list) : string =
    String.concatWith " " (toArpaList ps)

  fun ipaToArpa s = toArpaList (parseIpa s)
  fun arpaToIpa syms = toIpaString (parseArpa syms)
  fun ipaToXsampa s = toXsampaString (parseIpa s)
  fun xsampaToIpa s = toIpaString (parseXsampa s)
  fun arpaToXsampa syms = toXsampaString (parseArpa syms)
  fun xsampaToArpa s = toArpaList (parseXsampa s)

  fun placeScalar (pl : place) : real =
    case pl of
      Bilabial => 0.05
    | Labiodental => 0.12
    | Dental => 0.20
    | Alveolar => 0.28
    | Postalveolar => 0.36
    | Retroflex => 0.44
    | Palatal => 0.52
    | Velar => 0.62
    | Uvular => 0.72
    | Pharyngeal => 0.82
    | Glottal => 0.90
    | Front => 0.25
    | Central => 0.50
    | Back => 0.75
    | UnknownPlace => 0.0

  fun heightScalar (h : height) : real =
    case h of
      High => 1.0
    | NearHigh => 0.85
    | HighMid => 0.70
    | Mid => 0.55
    | LowMid => 0.40
    | NearLow => 0.25
    | Low => 0.10
    | NotVowel => 0.0

  fun b2r (b : bool) : real = if b then 1.0 else 0.0

  fun featureVector (p : phoneme) : real vector =
    let
      val f = #features p
      val m = #manner f
    in
      Vector.fromList [
        b2r (#voiced f),
        b2r (#sonorant f),
        b2r (#consonantal f),
        b2r (#syllabic f),
        b2r (#continuant f),
        b2r (#nasal f),
        b2r (#strident f),
        b2r (#rounded f),
        b2r (#tense f),
        b2r (m = Stop),
        b2r (m = Fricative),
        b2r (m = Affricate),
        b2r (m = Approximant orelse m = LateralApproximant),
        b2r (m = LateralApproximant),
        b2r (m = Tap orelse m = Trill),
        b2r (m = Silence),
        placeScalar (#place f),
        heightScalar (#height f)
      ]
    end

  fun phonemeDistance (a : phoneme, b : phoneme) : real =
    let
      val va = featureVector a
      val vb = featureVector b
      val n = Vector.length va
      fun loop (i, acc) =
        if i >= n then acc / Real.fromInt n
        else loop (i + 1, acc + Real.abs (Vector.sub (va, i) - Vector.sub (vb, i)))
    in
      loop (0, 0.0)
    end

  fun sonority (p : phoneme) : int =
    let
      val f = #features p
    in
      case #manner f of
        Silence => 0
      | Stop => 1
      | Affricate => 1
      | Fricative => 2
      | Nasal => 3
      | LateralApproximant => 4
      | Tap => 4
      | Trill => 4
      | Approximant => if #place f = Alveolar then 4 else 5
      | Vowel =>
          case #height f of
            High => 6
          | NearHigh => 6
          | _ => 7
    end

  val validOnset2 : StringSet.set =
    StringSet.fromList [
      "p l", "p \201\185", "p j",
      "b l", "b \201\185", "b j",
      "t \201\185", "t w", "t j", "t s",
      "d \201\185", "d w", "d j", "d z",
      "k l", "k \201\185", "k w", "k j",
      "\201\161 l", "\201\161 \201\185", "\201\161 w", "\201\161 j",
      "f l", "f \201\185", "f j",
      "v j",
      "\206\184 \201\185", "\206\184 w", "\206\184 j",
      "\202\131 \201\185",
      "s p", "s t", "s k", "s f", "s m", "s n", "s l", "s w", "s j",
      "h j", "m j", "n j", "l j"
    ]

  val validOnset3 : StringSet.set =
    StringSet.fromList [
      "s p l", "s p \201\185", "s p j",
      "s t \201\185", "s t j",
      "s k l", "s k \201\185", "s k w", "s k j"
    ]

  fun isValidOnset (cs : phoneme list) : bool =
    case cs of
      [] => true
    | [c] => #ipa c <> "\201\139" (* ng cannot start an English syllable *)
    | [c1, c2] =>
        let
          val key = #ipa c1 ^ " " ^ #ipa c2
        in
          StringSet.member (validOnset2, key)
          orelse (#ipa c1 <> "\201\139" andalso sonority c1 < sonority c2 andalso #manner (#features c1) <> Nasal)
        end
    | [c1, c2, c3] =>
        StringSet.member (validOnset3, #ipa c1 ^ " " ^ #ipa c2 ^ " " ^ #ipa c3)
    | _ => false

  fun splitMaxOnset (cluster : phoneme list) : phoneme list * phoneme list =
    let
      val n = List.length cluster
      fun tryCut k =
        if k >= n then (cluster, [])
        else
          let
            val coda = List.take (cluster, k)
            val onset = List.drop (cluster, k)
          in
            if isValidOnset onset then (coda, onset)
            else tryCut (k + 1)
          end
    in
      tryCut 0
    end

  fun maxStress (ps : phoneme list) : stress =
    List.foldl (fn (p, acc) =>
      case (#stress p, acc) of
        (Primary, _) => Primary
      | (_, Primary) => Primary
      | (Secondary, _) => Secondary
      | (_, Secondary) => Secondary
      | _ => Unstressed) Unstressed ps

  fun syllabifyWord (ps : phoneme list) : syllable list =
    let
      val n = List.length ps
      fun splitAtVowels (xs : phoneme list, curCons : phoneme list, acc : (phoneme list * phoneme) list)
          : (phoneme list * phoneme) list * phoneme list =
        case xs of
          [] => (List.rev acc, List.rev curCons)
        | x :: rest =>
            if #syllabic (#features x) then
              splitAtVowels (rest, [], (List.rev curCons, x) :: acc)
            else
              splitAtVowels (rest, x :: curCons, acc)
    in
      if n = 0 then []
      else
        case splitAtVowels (ps, [], []) of
          ([], tailCons) =>
            [{onset = tailCons, nucleus = [], coda = [], stress = Unstressed}]
        | ((firstOnset, firstV) :: restPairs, finalCoda) =>
            let
              fun build (curOnset, curV, pairs) =
                case pairs of
                  [] => [{onset = curOnset, nucleus = [curV], coda = finalCoda, stress = #stress curV}]
                | (cluster, nextV) :: more =>
                    let
                      val (coda, nextOnset) = splitMaxOnset cluster
                      val syl = {onset = curOnset, nucleus = [curV], coda = coda, stress = #stress curV}
                    in
                      syl :: build (nextOnset, nextV, more)
                    end
            in
              build (firstOnset, firstV, restPairs)
            end
    end

  fun syllabify (ps : phoneme list) : syllable list =
    let
      fun splitSil (xs, cur, acc) =
        case xs of
          [] =>
            let val acc' = if null cur then acc else List.rev cur :: acc
            in List.rev acc' end
        | x :: rest =>
            if #manner (#features x) = Silence then
              let val acc' = if null cur then acc else List.rev cur :: acc
              in splitSil (rest, [], acc') end
            else
              splitSil (rest, x :: cur, acc)
      val words = splitSil (ps, [], [])
    in
      List.concat (List.map syllabifyWord words)
    end

  fun formatSyllables (syls : syllable list) : string =
    let
      fun fmtSyl (s : syllable) : string =
        let
          val st = maxStress (#nucleus s)
          val body =
            String.concat (List.map #ipa (#onset s))
            ^ String.concat (List.map #ipa (#nucleus s))
            ^ String.concat (List.map #ipa (#coda s))
        in
          stressPrefixIpa st ^ body
        end
    in
      String.concatWith "." (List.map fmtSyl syls)
    end
end
