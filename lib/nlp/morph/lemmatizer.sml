(* Dictionary-aware and rule-based lemmatization over UPOS tags and documents
   (docs/plans/lib/nlp.md, M7).

   Implements: LEMMATIZER *)
structure Lemmatizer :> LEMMATIZER =
struct
  datatype pos = Noun | Verb | Adj | Adv | Other

  fun toLowerAscii s = String.map Char.toLower s
  fun toUpperAscii s = String.map Char.toUpper s

  fun uposToPos tag =
    case toUpperAscii tag of
      "NOUN" => Noun
    | "PROPN" => Noun
    | "VERB" => Verb
    | "AUX" => Verb
    | "ADJ" => Adj
    | "ADV" => Adv
    | _ => Other

  fun isVowelCh c =
    c = #"a" orelse c = #"e" orelse c = #"i" orelse c = #"o" orelse c = #"u"

  fun endsWith (s, suf) =
    let
      val ns = String.size s
      val nq = String.size suf
    in
      ns >= nq andalso String.substring (s, ns - nq, nq) = suf
    end

  fun stripSuf (s, suf) =
    String.substring (s, 0, String.size s - String.size suf)

  fun hasVowel s =
    let
      val n = String.size s
      fun lp i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in if isVowelCh c orelse (c = #"y" andalso i > 0) then true else lp (i + 1) end
    in
      lp 0
    end

  fun isUndoubleCons c =
    c = #"b" orelse c = #"d" orelse c = #"g" orelse c = #"m" orelse
    c = #"n" orelse c = #"p" orelse c = #"r" orelse c = #"t"

  fun undoubleIfNeeded stem =
    let
      val n = String.size stem
    in
      if n >= 3 then
        let
          val c1 = String.sub (stem, n - 1)
          val c2 = String.sub (stem, n - 2)
        in
          if c1 = c2 andalso isUndoubleCons c1 then
            (String.substring (stem, 0, n - 1), true)
          else (stem, false)
        end
      else (stem, false)
    end

  fun countVowelGroups s =
    let
      val n = String.size s
      fun lp (i, prevV, cnt) =
        if i >= n then cnt
        else
          let val v = isVowelCh (String.sub (s, i))
          in lp (i + 1, v, if v andalso not prevV then cnt + 1 else cnt) end
    in
      lp (0, false, 0)
    end

  fun needsSilentE stem =
    let
      val n = String.size stem
    in
      if n < 2 then false
      else
        let
          val c1 = String.sub (stem, n - 1)
          val c2 = String.sub (stem, n - 2)
          val vg = countVowelGroups stem
        in
          if c1 = #"c" orelse c1 = #"v" orelse c1 = #"z" then true
          else if (c1 = #"g" andalso (c2 = #"n" orelse c2 = #"r" orelse c2 = #"a" orelse c2 = #"u")) then true
          else if c1 = #"s" andalso (c2 = #"r" orelse c2 = #"a" orelse c2 = #"i" orelse c2 = #"o" orelse c2 = #"u") then true
          else if endsWith (stem, "at") orelse endsWith (stem, "ut") orelse
                  endsWith (stem, "id") orelse endsWith (stem, "ud") orelse
                  endsWith (stem, "bl") orelse endsWith (stem, "pl") orelse
                  endsWith (stem, "tl") orelse endsWith (stem, "dl") orelse
                  endsWith (stem, "gl") orelse endsWith (stem, "kl") then true
          else if vg = 1 andalso isVowelCh c2 andalso not (isVowelCh c1) andalso
                  c1 <> #"w" andalso c1 <> #"x" andalso c1 <> #"y" andalso
                  (n < 3 orelse not (isVowelCh (String.sub (stem, n - 3)))) then true
          else false
        end
    end

  fun lemmatizeNoun w =
    case NlpLemmaData.lookupNoun w of
      SOME lm => lm
    | NONE =>
        let
          val n = String.size w
        in
          if endsWith (w, "sses") then stripSuf (w, "es")
          else if endsWith (w, "xes") orelse endsWith (w, "zes") orelse
                  endsWith (w, "ches") orelse endsWith (w, "shes") then
            stripSuf (w, "es")
          else if n >= 4 andalso endsWith (w, "ies") andalso
                  not (isVowelCh (String.sub (w, n - 4))) then
            stripSuf (w, "ies") ^ "y"
          else if n >= 4 andalso endsWith (w, "men") then
            stripSuf (w, "men") ^ "man"
          else if n >= 3 andalso endsWith (w, "s") andalso
                  not (endsWith (w, "ss") orelse endsWith (w, "us") orelse
                       endsWith (w, "is") orelse endsWith (w, "as") orelse
                       endsWith (w, "os")) then
            stripSuf (w, "s")
          else w
        end

  fun lemmatizeVerb w =
    case NlpLemmaData.lookupVerb w of
      SOME lm => lm
    | NONE =>
        let
          val n = String.size w
        in
          if endsWith (w, "sses") orelse endsWith (w, "xes") orelse
             endsWith (w, "zes") orelse endsWith (w, "ches") orelse
             endsWith (w, "shes") then
            stripSuf (w, "es")
          else if n >= 4 andalso endsWith (w, "ies") andalso
                  not (isVowelCh (String.sub (w, n - 4))) then
            stripSuf (w, "ies") ^ "y"
          else if n >= 3 andalso endsWith (w, "s") andalso
                  not (endsWith (w, "ss") orelse endsWith (w, "us") orelse endsWith (w, "is")) then
            stripSuf (w, "s")
          else if n >= 5 andalso endsWith (w, "ying") then
            stripSuf (w, "ying") ^ "ie"
          else if n >= 5 andalso endsWith (w, "ing") then
            let
              val stem = stripSuf (w, "ing")
            in
              if hasVowel stem then
                let val (u, didUndouble) = undoubleIfNeeded stem
                in if didUndouble then u
                   else if needsSilentE stem then stem ^ "e"
                   else stem
                end
              else w
            end
          else if n >= 4 andalso endsWith (w, "ied") andalso
                  not (isVowelCh (String.sub (w, n - 4))) then
            stripSuf (w, "ied") ^ "y"
          else if n >= 4 andalso endsWith (w, "ed") then
            let
              val stem = stripSuf (w, "ed")
            in
              if hasVowel stem then
                let val (u, didUndouble) = undoubleIfNeeded stem
                in if didUndouble then u
                   else if needsSilentE stem then stem ^ "e"
                   else stem
                end
              else w
            end
          else w
        end

  fun lemmatizeAdj w =
    case NlpLemmaData.lookupAdj w of
      SOME lm => lm
    | NONE =>
        let
          val n = String.size w
        in
          if n >= 5 andalso endsWith (w, "iest") andalso
             not (isVowelCh (String.sub (w, n - 5))) then
            stripSuf (w, "iest") ^ "y"
          else if n >= 4 andalso endsWith (w, "ier") andalso
                  not (isVowelCh (String.sub (w, n - 4))) then
            stripSuf (w, "ier") ^ "y"
          else if n >= 5 andalso endsWith (w, "est") then
            let
              val stem = stripSuf (w, "est")
              val (u, didUndouble) = undoubleIfNeeded stem
            in
              if didUndouble then u
              else if needsSilentE stem then stem ^ "e"
              else stem
            end
          else if n >= 4 andalso endsWith (w, "er") then
            let
              val stem = stripSuf (w, "er")
              val (u, didUndouble) = undoubleIfNeeded stem
            in
              if didUndouble then u
              else if needsSilentE stem then stem ^ "e"
              else stem
            end
          else w
        end

  fun lemmatizeAdv w =
    case NlpLemmaData.lookupAdv w of
      SOME lm => lm
    | NONE => w

  fun lemmatizeEnglish p word =
    let
      val w = toLowerAscii word
    in
      if w = "" then ""
      else
        case p of
          Noun => lemmatizeNoun w
        | Verb => lemmatizeVerb w
        | Adj => lemmatizeAdj w
        | Adv => lemmatizeAdv w
        | Other => w
    end

  val nounRules = [
    ("s", ""), ("ses", "s"), ("xes", "x"), ("zes", "z"),
    ("ches", "ch"), ("shes", "sh"), ("men", "man"), ("ies", "y")
  ]

  val verbRules = [
    ("s", ""), ("ies", "y"), ("es", "e"), ("es", ""),
    ("ed", "e"), ("ed", ""), ("ied", "y"),
    ("ing", "e"), ("ing", ""), ("ying", "ie")
  ]

  val adjRules = [
    ("er", ""), ("est", ""), ("er", "e"), ("est", "e"),
    ("ier", "y"), ("iest", "y")
  ]

  fun morphy {lookup} p word =
    let
      val w = toLowerAscii word
      fun lookupExc () =
        case p of
          Noun => NlpLemmaData.lookupNoun w
        | Verb => NlpLemmaData.lookupVerb w
        | Adj => NlpLemmaData.lookupAdj w
        | Adv => NlpLemmaData.lookupAdv w
        | Other => NONE
      fun tryRules [] = w
        | tryRules ((suf, rep) :: rest) =
            if endsWith (w, suf) andalso String.size w > String.size suf then
              let
                val base = stripSuf (w, suf)
                val cand = base ^ rep
                val (u, didUndouble) =
                  if (suf = "ing" orelse suf = "ed" orelse suf = "er" orelse suf = "est") andalso rep = "" then
                    undoubleIfNeeded base
                  else (base, false)
              in
                if lookup (p, cand) then cand
                else if didUndouble andalso lookup (p, u) then u
                else tryRules rest
              end
            else tryRules rest
      fun morphRules () =
        case p of
          Noun => tryRules nounRules
        | Verb => tryRules verbRules
        | Adj => tryRules adjRules
        | Adv => w
        | Other => w
    in
      if w = "" then ""
      else if lookup (p, w) then w
      else
        case lookupExc () of
          SOME exc => if lookup (p, exc) then exc else morphRules ()
        | NONE => morphRules ()
    end

  fun fromStemFn stemFn p word =
    let
      val low = toLowerAscii word
      val cands0 = stemFn word
      val cands =
        case cands0 of
          [] => if low = word then [] else stemFn low
        | _ => cands0
    in
      case cands of
        [] => low
      | [single] => single
      | first :: _ =>
          let
            val heuristic = lemmatizeEnglish p word
            fun findMatch [] = first
              | findMatch (c :: cs) = if toLowerAscii c = heuristic then c else findMatch cs
          in
            findMatch cands
          end
    end

  fun lemmatizeDoc lemmaFn doc =
    let
      val toks = NlpDoc.tokens doc
      fun updateTok (tok : NlpDoc.token) : NlpDoc.token =
        let
          val p =
            case #upos tok of
              SOME u => uposToPos u
            | NONE => Other
          val lm = lemmaFn p (#form tok)
        in
          {
            id = #id tok,
            form = #form tok,
            span = #span tok,
            lemma = SOME lm,
            upos = #upos tok,
            xpos = #xpos tok,
            feats = #feats tok,
            head = #head tok,
            deprel = #deprel tok,
            spaceAfter = #spaceAfter tok
          }
        end
      val updated = Vector.map updateTok toks
    in
      NlpDoc.withTokens updated doc
    end
end
