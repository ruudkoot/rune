(* XQuery and XPath Full Text 3.0 positional AllMatches interval algebra,
   UAX #29-compliant word/sentence/paragraph tokenization, NFD diacritics
   stripping, wildcard matcher, English Porter2 (Snowball) stemmer,
   pluggable linguistic callbacks, and BM25 relevance scoring
   (docs/plans/lib/xml-part2.md, M9 / D6). *)

structure XQueryFullText =
struct
  open XQueryAst

  type ft_linguistic = {
    stem : string * string -> string,
    thesaurus : string * string -> string list,
    stopWords : string -> string list
  }

  (* ---- Built-in English Porter2 (Snowball) Stemmer ---- *)

  structure Porter2 =
  struct
    fun isVowel c =
      c = #"a" orelse c = #"e" orelse c = #"i" orelse c = #"o" orelse c = #"u" orelse c = #"y"

    fun isDouble s =
      let val n = size s
      in
        if n < 2 then false
        else
          let val tail = String.extract (s, n - 2, NONE)
          in
            tail = "bb" orelse tail = "dd" orelse tail = "ff" orelse
            tail = "gg" orelse tail = "mm" orelse tail = "nn" orelse
            tail = "pp" orelse tail = "rr" orelse tail = "tt"
          end
      end

    fun isValidLiEnding c =
      c = #"c" orelse c = #"d" orelse c = #"e" orelse c = #"g" orelse c = #"h" orelse
      c = #"k" orelse c = #"m" orelse c = #"n" orelse c = #"r" orelse c = #"t"

    fun hasVowel s = CharVector.exists isVowel s

    fun isShortSyllableAt (s : string, i : int) : bool =
      let val n = size s
      in
        if i = 0 then
          n >= 2 andalso isVowel (String.sub (s, 0)) andalso not (isVowel (String.sub (s, 1)))
        else if i > 0 andalso i + 1 < n then
          let
            val prev = String.sub (s, i - 1)
            val cur = String.sub (s, i)
            val next = String.sub (s, i + 1)
          in
            not (isVowel prev) andalso isVowel cur andalso not (isVowel next) andalso
            next <> #"w" andalso next <> #"x" andalso next <> #"Y"
          end
        else false
      end

    fun endsWithShortSyllable s =
      let val n = size s
      in
        if n = 2 then isShortSyllableAt (s, 0)
        else if n >= 3 then isShortSyllableAt (s, n - 2)
        else false
      end

    fun findR1 (s : string) : int =
      let
        val n = size s
        fun scan i seenVowel =
          if i >= n then n
          else if isVowel (String.sub (s, i)) then scan (i + 1) true
          else if seenVowel then i + 1
          else scan (i + 1) false
      in
        if String.isPrefix "gener" s then 5
        else if String.isPrefix "commun" s then 6
        else if String.isPrefix "arsen" s then 5
        else scan 0 false
      end

    fun findR2 (s : string, r1 : int) : int =
      let
        val n = size s
        fun scan i seenVowel =
          if i >= n then n
          else if isVowel (String.sub (s, i)) then scan (i + 1) true
          else if seenVowel then i + 1
          else scan (i + 1) false
      in
        scan r1 false
      end

    fun isShortWord (s : string, r1 : int) : bool =
      r1 >= size s andalso endsWithShortSyllable s

    fun markY (s : string) : string =
      let
        val cs = String.explode s
        fun go (_, []) = []
          | go (prevVowel, #"y" :: rest) =
              if prevVowel then #"Y" :: go (false, rest)
              else #"y" :: go (true, rest)
          | go (_, c :: rest) = c :: go (isVowel c, rest)
      in
        String.implode (go (true, cs))
      end

    fun stripPrefixApos s =
      if size s > 0 andalso String.sub (s, 0) = #"'" then String.extract (s, 1, NONE) else s

    fun dropSuffix (s : string, k : int) : string =
      String.substring (s, 0, size s - k)

    fun step0 s =
      if String.isSuffix "'s'" s then dropSuffix (s, 3)
      else if String.isSuffix "'s" s then dropSuffix (s, 2)
      else if String.isSuffix "'" s then dropSuffix (s, 1)
      else s

    fun step1a s =
      if String.isSuffix "sses" s then dropSuffix (s, 2)
      else if String.isSuffix "ied" s orelse String.isSuffix "ies" s then
        let val base = dropSuffix (s, 3)
        in if size base > 1 then base ^ "i" else base ^ "ie" end
      else if String.isSuffix "us" s orelse String.isSuffix "ss" s then s
      else if String.isSuffix "s" s then
        let
          val n = size s
          val checkPart = if n >= 2 then String.substring (s, 0, n - 2) else ""
        in
          if hasVowel checkPart then dropSuffix (s, 1) else s
        end
      else s

    fun isPost1aInvariant s =
      s = "inning" orelse s = "outing" orelse s = "canning" orelse
      s = "herring" orelse s = "earring" orelse s = "proceed" orelse
      s = "exceed" orelse s = "succeed"

    fun step1b (s : string, r1 : int) : string =
      let
        fun tryEdIng suf =
          if String.isSuffix suf s then
            let val base = dropSuffix (s, size suf)
            in
              if hasVowel base then
                let
                  val b1 =
                    if String.isSuffix "at" base orelse String.isSuffix "bl" base orelse String.isSuffix "iz" base then
                      base ^ "e"
                    else if isDouble base then
                      dropSuffix (base, 1)
                    else if isShortWord (base, findR1 base) then
                      base ^ "e"
                    else base
                in SOME b1 end
              else SOME s
            end
          else NONE
      in
        if String.isSuffix "eedly" s then
          if size s - 5 >= r1 then dropSuffix (s, 3) else s
        else if String.isSuffix "eed" s then
          if size s - 3 >= r1 then dropSuffix (s, 1) else s
        else
          case tryEdIng "ingly" of
            SOME r => r
          | NONE =>
              (case tryEdIng "edly" of
                 SOME r => r
               | NONE =>
                   (case tryEdIng "ing" of
                      SOME r => r
                    | NONE =>
                        (case tryEdIng "ed" of
                           SOME r => r
                         | NONE => s)))
      end

    fun step1c s =
      let val n = size s
      in
        if n > 2 andalso (String.sub (s, n - 1) = #"y" orelse String.sub (s, n - 1) = #"Y")
           andalso not (isVowel (String.sub (s, n - 2)))
        then dropSuffix (s, 1) ^ "i"
        else s
      end

    val step2Table : (string * string) list = [
      ("ational", "ate"), ("tional", "tion"), ("enci", "ence"), ("anci", "ance"),
      ("abli", "able"), ("entli", "ent"), ("izer", "ize"), ("ization", "ize"),
      ("ation", "ate"), ("ator", "ate"), ("alism", "al"), ("aliti", "al"),
      ("alli", "al"), ("fulness", "ful"), ("ousli", "ous"), ("ousness", "ous"),
      ("iveness", "ive"), ("iviti", "ive"), ("biliti", "ble"), ("bli", "ble"),
      ("fulli", "ful"), ("lessli", "less")
    ]

    fun step2 (s : string, r1 : int) : string =
      let
        (* Find longest matching suffix among table + ogi + li *)
        fun bestMatch ([], best) = best
          | bestMatch ((suf, rep) :: rest, best) =
              if String.isSuffix suf s then
                case best of
                  NONE => bestMatch (rest, SOME (suf, rep))
                | SOME (bs, _) => if size suf > size bs then bestMatch (rest, SOME (suf, rep)) else bestMatch (rest, best)
              else bestMatch (rest, best)
        val cand0 = bestMatch (step2Table, NONE)
        val cand1 =
          if String.isSuffix "ogi" s then
            case cand0 of
              NONE => SOME ("ogi", "og")
            | SOME (bs, _) => if 3 > size bs then SOME ("ogi", "og") else cand0
          else cand0
        val cand2 =
          if String.isSuffix "li" s then
            case cand1 of
              NONE => SOME ("li", "")
            | SOME (bs, _) => if 2 > size bs then SOME ("li", "") else cand1
          else cand1
      in
        case cand2 of
          NONE => s
        | SOME (suf, rep) =>
            let val idx = size s - size suf
            in
              if idx < r1 then s
              else if suf = "ogi" then
                if idx > 0 andalso String.sub (s, idx - 1) = #"l" then dropSuffix (s, 1) else s
              else if suf = "li" then
                if idx > 0 andalso isValidLiEnding (String.sub (s, idx - 1)) then dropSuffix (s, 2) else s
              else dropSuffix (s, size suf) ^ rep
            end
      end

    val step3Table : (string * string) list = [
      ("ational", "ate"), ("tional", "tion"), ("alize", "al"),
      ("icate", "ic"), ("iciti", "ic"), ("ical", "ic"),
      ("ful", ""), ("ness", ""), ("ative", "")
    ]

    fun step3 (s : string, r1 : int, r2 : int) : string =
      let
        fun bestMatch ([], best) = best
          | bestMatch ((suf, rep) :: rest, best) =
              if String.isSuffix suf s then
                case best of
                  NONE => bestMatch (rest, SOME (suf, rep))
                | SOME (bs, _) => if size suf > size bs then bestMatch (rest, SOME (suf, rep)) else bestMatch (rest, best)
              else bestMatch (rest, best)
      in
        case bestMatch (step3Table, NONE) of
          NONE => s
        | SOME (suf, rep) =>
            let val idx = size s - size suf
            in
              if suf = "ative" then
                if idx >= r2 then dropSuffix (s, 5) else s
              else if idx >= r1 then dropSuffix (s, size suf) ^ rep
              else s
            end
      end

    val step4Sufs : string list = [
      "ement", "ance", "ence", "able", "ible", "ment",
      "ant", "ent", "ism", "ate", "iti", "ous", "ive", "ize", "ion",
      "al", "er", "ic"
    ]

    fun step4 (s : string, r2 : int) : string =
      let
        fun bestMatch ([], best) = best
          | bestMatch (suf :: rest, best) =
              if String.isSuffix suf s then
                case best of
                  NONE => bestMatch (rest, SOME suf)
                | SOME bs => if size suf > size bs then bestMatch (rest, SOME suf) else bestMatch (rest, best)
              else bestMatch (rest, best)
      in
        case bestMatch (step4Sufs, NONE) of
          NONE => s
        | SOME suf =>
            let val idx = size s - size suf
            in
              if idx < r2 then s
              else if suf = "ion" then
                if idx > 0 andalso (String.sub (s, idx - 1) = #"s" orelse String.sub (s, idx - 1) = #"t") then
                  dropSuffix (s, 3)
                else s
              else dropSuffix (s, size suf)
            end
      end

    fun step5 (s : string, r1 : int, r2 : int) : string =
      let val n = size s
      in
        if n > 0 andalso String.sub (s, n - 1) = #"e" then
          let val base = dropSuffix (s, 1)
          in
            if n - 1 >= r2 then base
            else if n - 1 >= r1 andalso not (endsWithShortSyllable base) then base
            else s
          end
        else if n >= 2 andalso String.sub (s, n - 1) = #"l" andalso String.sub (s, n - 2) = #"l" andalso n - 1 >= r2 then
          dropSuffix (s, 1)
        else s
      end

    fun stemEnglish (raw : string) : string =
      let
        val lower = Ascii.toLower raw
      in
        case lower of
          "skis" => "ski"
        | "skies" => "sky"
        | "dying" => "die"
        | "lying" => "lie"
        | "tying" => "tie"
        | "idly" => "idl"
        | "gently" => "gentl"
        | "ugly" => "ugli"
        | "early" => "earli"
        | "only" => "onli"
        | "singly" => "singl"
        | "sky" => "sky"
        | "news" => "news"
        | "howe" => "howe"
        | "atlas" => "atlas"
        | "cosmos" => "cosmos"
        | "bias" => "bias"
        | "andes" => "andes"
        | _ =>
            if size lower <= 2 then lower
            else
              let
                val s0 = markY (stripPrefixApos lower)
                val r1 = findR1 s0
                val r2 = findR2 (s0, r1)
                val s1 = step0 s0
                val s2 = step1a s1
              in
                if isPost1aInvariant s2 then
                  String.map (fn #"Y" => #"y" | c => c) s2
                else
                  let
                    val s3 = step1b (s2, r1)
                    val s4 = step1c s3
                    val s5 = step2 (s4, r1)
                    val s6 = step3 (s5, r1, r2)
                    val s7 = step4 (s6, r2)
                    val s8 = step5 (s7, r1, r2)
                  in
                    String.map (fn #"Y" => #"y" | c => c) s8
                  end
              end
      end
  end

  val defaultEnglishStopWords : string list = [
    "a", "an", "and", "are", "as", "at", "be", "but", "by", "for",
    "if", "in", "into", "is", "it", "no", "not", "of", "on", "or",
    "such", "that", "the", "their", "then", "there", "these", "they",
    "this", "to", "was", "will", "with"
  ]

  val defaultLinguistic : ft_linguistic = {
    stem = fn (lang, tok) =>
      let val l = Ascii.toLower lang
      in
        if l = "" orelse l = "en" orelse String.isPrefix "en-" l then
          Porter2.stemEnglish tok
        else Ascii.toLower tok
      end,
    thesaurus = fn _ => [],
    stopWords = fn lang =>
      let val l = Ascii.toLower lang
      in
        if l = "" orelse l = "en" orelse String.isPrefix "en-" l then
          defaultEnglishStopWords
        else []
      end
  }

  (* ---- Unicode Normalization, Case Folding, Diacritics Stripping ---- *)

  fun stripDiacritics (s : string) : string =
    let
      val nfdStr = Normalize.nfd s
      val cps = Utf8.explode nfdStr
      fun keepCp cp =
        case CodePoint.category cp of
          CodePoint.NonspacingMark => false
        | CodePoint.SpacingMark => false
        | _ => Normalize.combiningClass cp = 0
    in
      Utf8.implode (List.filter keepCp cps)
    end

  fun toLowerUtf8 (s : string) : string =
    Utf8.implode (List.map CodePoint.toLower (Utf8.explode s))

  fun isAllLowerUtf8 (s : string) : bool =
    List.all (fn cp =>
      case CodePoint.category cp of
        CodePoint.UppercaseLetter => false
      | CodePoint.TitlecaseLetter => false
      | _ => true) (Utf8.explode s)

  fun isAllUpperUtf8 (s : string) : bool =
    List.all (fn cp =>
      case CodePoint.category cp of
        CodePoint.LowercaseLetter => false
      | CodePoint.TitlecaseLetter => false
      | _ => true) (Utf8.explode s)

  (* ---- UAX #29 Word / Sentence / Paragraph Tokenization ---- *)

  type token = {
    raw : string,
    pos : int,
    sentence : int,
    paragraph : int
  }

  fun isWordCp cp =
    case CodePoint.major (CodePoint.category cp) of
      CodePoint.Letter => true
    | CodePoint.Number => true
    | CodePoint.Mark => true
    | _ => false

  fun isMidWordJoiner cp =
    cp = 0x27 orelse cp = 0x2019 orelse cp = 0x5F (* apostrophe, curly apostrophe, underscore *)

  fun isSentenceEndCp cp =
    cp = 0x2E orelse cp = 0x21 orelse cp = 0x3F (* . ! ? *)

  fun isBlockElementName (loc : string) : bool =
    let val l = Ascii.toLower loc
    in
      l = "p" orelse l = "para" orelse l = "div" orelse l = "section" orelse
      l = "article" orelse l = "li" orelse l = "tr" orelse l = "blockquote" orelse
      l = "h1" orelse l = "h2" orelse l = "h3" orelse l = "h4" orelse l = "h5" orelse l = "h6" orelse
      l = "chapter" orelse l = "title" orelse l = "item" orelse l = "entry"
    end

  fun tokenizeTextInto (s : string, posRef : int ref, sentRef : int ref, paraRef : int ref, accRev : token list ref) : unit =
    let
      val cps = Vector.fromList (Utf8.explode s)
      val n = Vector.length cps
      fun loop i =
        if i >= n then ()
        else
          let val cp = Vector.sub (cps, i)
          in
            if isWordCp cp then
              let
                fun scanWord j acc =
                  if j >= n then (j, List.rev acc)
                  else
                    let val c2 = Vector.sub (cps, j)
                    in
                      if isWordCp c2 then scanWord (j + 1) (c2 :: acc)
                      else if isMidWordJoiner c2 andalso j + 1 < n andalso isWordCp (Vector.sub (cps, j + 1)) then
                        scanWord (j + 1) (c2 :: acc)
                      else (j, List.rev acc)
                    end
                val (nextI, wCps) = scanWord (i + 1) [cp]
                val p = !posRef + 1
                val () = posRef := p
                val tok : token = {
                  raw = Utf8.implode wCps,
                  pos = p,
                  sentence = !sentRef,
                  paragraph = !paraRef
                }
              in
                accRev := tok :: !accRev;
                loop nextI
              end
            else if isSentenceEndCp cp then
              (* Check that it isn't a decimal point between digits *)
              let
                val isDecimalDot =
                  cp = 0x2E andalso i > 0 andalso i + 1 < n andalso
                  CodePoint.category (Vector.sub (cps, i - 1)) = CodePoint.DecimalNumber andalso
                  CodePoint.category (Vector.sub (cps, i + 1)) = CodePoint.DecimalNumber
              in
                if not isDecimalDot then sentRef := !sentRef + 1 else ();
                loop (i + 1)
              end
            else if cp = 0x0A then
              if i + 1 < n andalso Vector.sub (cps, i + 1) = 0x0A then
                (paraRef := !paraRef + 1; sentRef := !sentRef + 1; loop (i + 2))
              else loop (i + 1)
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun tokenizeItem (ignoreNodes : Xdm.node list, item : Xdm.item) : token list =
    let
      val posRef = ref 0
      val sentRef = ref 1
      val paraRef = ref 1
      val accRev = ref ([] : token list)

      fun isIgnored n = List.exists (fn ig => Xdm.sameNode (n, ig)) ignoreNodes

      fun walkNode (n : Xdm.node) : unit =
        if isIgnored n then ()
        else
          case Xdm.nodeKind n of
            Xdm.DocumentNode => List.app walkNode (Xdm.children n)
          | Xdm.ElementNode =>
              let
                val isBlock =
                  case Xdm.nodeName n of
                    SOME q => isBlockElementName (#localName q)
                  | NONE => false
                val startPos = !posRef
                val () = if isBlock andalso startPos > 0 then (paraRef := !paraRef + 1; sentRef := !sentRef + 1) else ()
                val () = List.app walkNode (Xdm.children n)
                val () = if isBlock andalso !posRef > startPos then (paraRef := !paraRef + 1; sentRef := !sentRef + 1) else ()
              in () end
          | Xdm.TextNode => tokenizeTextInto (Xdm.stringValue n, posRef, sentRef, paraRef, accRev)
          | Xdm.AttributeNode => tokenizeTextInto (Xdm.stringValue n, posRef, sentRef, paraRef, accRev)
          | Xdm.CommentNode => tokenizeTextInto (Xdm.stringValue n, posRef, sentRef, paraRef, accRev)
          | Xdm.PINode => tokenizeTextInto (Xdm.stringValue n, posRef, sentRef, paraRef, accRev)
          | Xdm.NamespaceNode => tokenizeTextInto (Xdm.stringValue n, posRef, sentRef, paraRef, accRev)

      val () =
        case item of
          Xdm.Node n => walkNode n
        | _ => tokenizeTextInto (XPathEval.stringValueOfItem item, posRef, sentRef, paraRef, accRev)
    in
      List.rev (!accRev)
    end

  fun tokenizeQueryWords (s : string, wildcards : bool) : string list =
    if not wildcards then
      let
        val posRef = ref 0
        val sentRef = ref 1
        val paraRef = ref 1
        val accRev = ref ([] : token list)
      in
        tokenizeTextInto (s, posRef, sentRef, paraRef, accRev);
        List.map #raw (List.rev (!accRev))
      end
    else
      (* Preserve Full Text wildcard tokens like "run.*", "c.{1,2}t", "a\.b" *)
      let
        fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      in
        String.tokens isWs s
      end

  (* ---- Full Text 3.0 Wildcard Matcher (section 3.4.5) ---- *)

  datatype wc_atom =
      WCLit of int
    | WCAny of int * int option (* min, maxOpt *)

  fun parseWildcardPattern (pat : string) : wc_atom list =
    let
      val cps = Vector.fromList (Utf8.explode pat)
      val n = Vector.length cps
      val maxQuant = 100000
      fun readInt i acc sawDigit =
        if i < n andalso Vector.sub (cps, i) >= 0x30 andalso Vector.sub (cps, i) <= 0x39 then
          let
            val d = Vector.sub (cps, i) - 0x30
            val nextAcc =
              if acc > maxQuant then
                fail ("FTDY0020", "Wildcard quantifier exceeds limit in '" ^ pat ^ "'", NONE)
              else acc * 10 + d
          in
            readInt (i + 1) nextAcc true
          end
        else if not sawDigit then
          fail ("FTDY0020", "Expected digits in wildcard quantifier in '" ^ pat ^ "'", NONE)
        else (i, acc)
      fun loop i acc =
        if i >= n then List.rev acc
        else
          let val c = Vector.sub (cps, i)
          in
            if c = 0x5C then (* backslash escape *)
              if i + 1 < n then
                loop (i + 2) (WCLit (Vector.sub (cps, i + 1)) :: acc)
              else fail ("FTDY0020", "Trailing backslash in wildcard pattern '" ^ pat ^ "'", NONE)
            else if c = 0x2E then (* '.' *)
              if i + 1 < n then
                let val next = Vector.sub (cps, i + 1)
                in
                  if next = 0x3F then loop (i + 2) (WCAny (0, SOME 1) :: acc)
                  else if next = 0x2A then loop (i + 2) (WCAny (0, NONE) :: acc)
                  else if next = 0x2B then loop (i + 2) (WCAny (1, NONE) :: acc)
                  else if next = 0x7B then (* .{n,m} *)
                    let
                      val (i1, lo) = readInt (i + 2) 0 false
                    in
                      if i1 < n andalso Vector.sub (cps, i1) = 0x7D then
                        loop (i1 + 1) (WCAny (lo, SOME lo) :: acc)
                      else if i1 < n andalso Vector.sub (cps, i1) = 0x2C then
                        if i1 + 1 < n andalso Vector.sub (cps, i1 + 1) = 0x7D then
                          loop (i1 + 2) (WCAny (lo, NONE) :: acc)
                        else
                          let val (i2, hi) = readInt (i1 + 1) 0 false
                          in
                            if i2 < n andalso Vector.sub (cps, i2) = 0x7D then
                              if hi < lo then
                                fail ("FTDY0020", "Wildcard quantifier upper bound < lower bound in '" ^ pat ^ "'", NONE)
                              else loop (i2 + 1) (WCAny (lo, SOME hi) :: acc)
                            else fail ("FTDY0020", "Invalid wildcard quantifier in '" ^ pat ^ "'", NONE)
                          end
                      else fail ("FTDY0020", "Invalid wildcard quantifier in '" ^ pat ^ "'", NONE)
                    end
                  else loop (i + 1) (WCAny (1, SOME 1) :: acc)
                end
              else loop (i + 1) (WCAny (1, SOME 1) :: acc)
            else loop (i + 1) (WCLit c :: acc)
          end
    in
      loop 0 []
    end

  fun matchWildcard (pat : string, target : string) : bool =
    let
      val atoms = Vector.fromList (parseWildcardPattern pat)
      val m = Vector.length atoms
      val tCps = Vector.fromList (Utf8.explode target)
      val n = Vector.length tCps
      (* O(n) per atom DP transition: dp[j] = reachable target index j after first i atoms *)
      fun step (ai, reachable : bool vector) : bool vector =
        let
          val next = Array.array (n + 1, false)
          val atom = Vector.sub (atoms, ai)
          val () =
            case atom of
              WCLit c =>
                let
                  fun run j =
                    if j >= n then ()
                    else
                      (if Vector.sub (reachable, j) andalso Vector.sub (tCps, j) = c then
                         Array.update (next, j + 1, true)
                       else ();
                       run (j + 1))
                in run 0 end
            | WCAny (lo, hiOpt) =>
                let
                  val hi = case hiOpt of SOME h => Int.min (n, h) | NONE => n
                  fun run (k, inWin) =
                    if k > n then ()
                    else
                      let
                        val addIdx = k - lo
                        val remIdx = k - hi - 1
                        val w1 =
                          if addIdx >= 0 andalso addIdx <= n andalso Vector.sub (reachable, addIdx) then inWin + 1
                          else inWin
                        val w2 =
                          if remIdx >= 0 andalso remIdx <= n andalso Vector.sub (reachable, remIdx) then w1 - 1
                          else w1
                        val () = if w2 > 0 then Array.update (next, k, true) else ()
                      in
                        run (k + 1, w2)
                      end
                in
                  if lo <= hi then run (0, 0) else ()
                end
        in
          Array.vector next
        end
      val init = Vector.tabulate (n + 1, fn j => j = 0)
      fun all i r =
        if i >= m then Vector.sub (r, n)
        else all (i + 1) (step (i, r))
    in
      all 0 init
    end

  (* ---- Effective Match Options ---- *)

  type eff_opts = {
    caseOpt : ft_case_opt,
    diacriticsSensitive : bool,
    stemming : bool,
    wildcards : bool,
    language : string,
    stopWords : string list,
    thesaurus : ft_thesaurus_spec
  }

  val defaultEffOpts : eff_opts = {
    caseOpt = FTCaseInsensitive,
    diacriticsSensitive = false,
    stemming = false,
    wildcards = false,
    language = "en",
    stopWords = [],
    thesaurus = FTThesaurusNone
  }

  fun applyMatchOpts (ling : ft_linguistic, base : eff_opts, opts : ft_match_opt list) : eff_opts =
    let
      fun resolveStop (lang : string) (sp : ft_stop_spec) : string list =
        case sp of
          FTStopDefault => #stopWords ling lang
        | FTStopNone => []
        | FTStopWordsList ws => List.map toLowerUtf8 ws
        | FTStopAt _ => #stopWords ling lang
        | FTStopUnion (b, ws) => resolveStop lang b @ List.map toLowerUtf8 ws
        | FTStopExcept (b, ws) =>
            let val ex = List.map toLowerUtf8 ws
            in List.filter (fn w => not (List.exists (fn e => e = w) ex)) (resolveStop lang b) end

      fun applyOne (opt, cur : eff_opts) : eff_opts =
        case opt of
          FTCase c =>
            {caseOpt = c, diacriticsSensitive = #diacriticsSensitive cur, stemming = #stemming cur,
             wildcards = #wildcards cur, language = #language cur, stopWords = #stopWords cur, thesaurus = #thesaurus cur}
        | FTDiacritics d =>
            {caseOpt = #caseOpt cur, diacriticsSensitive = d, stemming = #stemming cur,
             wildcards = #wildcards cur, language = #language cur, stopWords = #stopWords cur, thesaurus = #thesaurus cur}
        | FTStemming s =>
            {caseOpt = #caseOpt cur, diacriticsSensitive = #diacriticsSensitive cur, stemming = s,
             wildcards = #wildcards cur, language = #language cur, stopWords = #stopWords cur, thesaurus = #thesaurus cur}
        | FTWildcards w =>
            {caseOpt = #caseOpt cur, diacriticsSensitive = #diacriticsSensitive cur, stemming = #stemming cur,
             wildcards = w, language = #language cur, stopWords = #stopWords cur, thesaurus = #thesaurus cur}
        | FTLanguage l =>
            {caseOpt = #caseOpt cur, diacriticsSensitive = #diacriticsSensitive cur, stemming = #stemming cur,
             wildcards = #wildcards cur, language = l, stopWords = #stopWords cur, thesaurus = #thesaurus cur}
        | FTStopWords sp =>
            {caseOpt = #caseOpt cur, diacriticsSensitive = #diacriticsSensitive cur, stemming = #stemming cur,
             wildcards = #wildcards cur, language = #language cur,
             stopWords = resolveStop (#language cur) sp, thesaurus = #thesaurus cur}
        | FTThesaurus th =>
            {caseOpt = #caseOpt cur, diacriticsSensitive = #diacriticsSensitive cur, stemming = #stemming cur,
             wildcards = #wildcards cur, language = #language cur, stopWords = #stopWords cur, thesaurus = th}
    in
      List.foldl applyOne base opts
    end

  fun normalizeToken (ling : ft_linguistic, opts : eff_opts, raw : string, isPattern : bool) : string =
    let
      val s1 = if #diacriticsSensitive opts then Normalize.nfc raw else stripDiacritics raw
      val s2 =
        case #caseOpt opts of
          FTCaseSensitive => s1
        | _ => toLowerUtf8 s1
      val s3 =
        if #stemming opts andalso not (isPattern andalso #wildcards opts) then
          #stem ling (#language opts, s2)
        else s2
    in
      s3
    end

  fun tokenMatchesQuery (ling : ft_linguistic, opts : eff_opts, docRaw : string, qWord : string) : bool =
    let
      val caseOk =
        case #caseOpt opts of
          FTLowercase => isAllLowerUtf8 docRaw
        | FTUppercase => isAllUpperUtf8 docRaw
        | _ => true
    in
      if not caseOk then false
      else
        let
          val dNorm = normalizeToken (ling, opts, docRaw, false)
          val qNorm = normalizeToken (ling, opts, qWord, true)
        in
          if #wildcards opts then matchWildcard (qNorm, dNorm)
          else dNorm = qNorm
        end
    end

  fun isStopWord (opts : eff_opts, word : string) : bool =
    if null (#stopWords opts) then false
    else
      let val low = toLowerUtf8 (stripDiacritics word)
      in List.exists (fn sw => sw = low) (#stopWords opts) end

  (* ---- Positional AllMatches Interval Algebra (Full Text 3.0 section 4.2) ---- *)

  type string_match = {
    startPos : int,
    endPos : int,
    startSent : int,
    endSent : int,
    startPara : int,
    endPara : int,
    isContiguous : bool
  }

  type ft_match = {
    includes : string_match list,
    excludes : string_match list,
    weight : real
  }

  type all_matches = ft_match list

  fun smStartUnit (u : ft_unit) (sm : string_match) : int =
    case u of
      FTWordsUnit => #startPos sm
    | FTSentencesUnit => #startSent sm
    | FTParagraphsUnit => #startPara sm

  fun smEndUnit (u : ft_unit) (sm : string_match) : int =
    case u of
      FTWordsUnit => #endPos sm
    | FTSentencesUnit => #endSent sm
    | FTParagraphsUnit => #endPara sm

  fun sortStringMatches (sms : string_match list) : string_match list =
    let
      fun cmp (a : string_match, b : string_match) =
        case Int.compare (#startPos a, #startPos b) of
          EQUAL => Int.compare (#endPos a, #endPos b)
        | ord => ord
    in
      ListSort.sort cmp sms
    end

  val maxAllMatches = 10000

  fun evalRangeBounds (evalExpr : expr -> Xdm.seq, r : ft_range) : IntInf.int * IntInf.int option =
    let
      fun toIntInf e =
        case XPathEval.atomize (evalExpr e) of
          [a] =>
            let val iv = XdmAtomic.castBuiltin (a, XdmAtomic.Integer)
            in
              case #value iv of
                XdmAtomic.AInteger n => n
              | _ => fail ("XPTY0004", "Full Text range bound must be an integer", NONE)
            end
        | _ => fail ("XPTY0004", "Full Text range bound must be a single integer", NONE)
    in
      case r of
        FTExactly e => let val n = toIntInf e in (n, SOME n) end
      | FTAtLeast e => (toIntInf e, NONE)
      | FTAtMost e => (IntInf.fromInt 0, SOME (toIntInf e))
      | FTFromTo (a, b) => (toIntInf a, SOME (toIntInf b))
    end

  fun inRange (n : int, lo : IntInf.int, hiOpt : IntInf.int option) : bool =
    let val ni = IntInf.fromInt n
    in
      IntInf.>= (ni, lo) andalso (case hiOpt of NONE => true | SOME hi => IntInf.<= (ni, hi))
    end

  fun combineAnd (a : all_matches, b : all_matches) : all_matches =
    let
      val la = List.length a
      val lb = List.length b
    in
      if la = 0 orelse lb = 0 then []
      else if IntInf.> (IntInf.* (IntInf.fromInt la, IntInf.fromInt lb), IntInf.fromInt maxAllMatches) then
        fail ("FOER0000", "Full Text match combination exceeded limit (" ^ Int.toString maxAllMatches ^ ")", NONE)
      else
        List.concat (List.map (fn m1 =>
          List.map (fn m2 => {
            includes = #includes m1 @ #includes m2,
            excludes = #excludes m1 @ #excludes m2,
            weight = (#weight m1 + #weight m2) * 0.5
          }) b) a)
    end

  (* Full Text 3.0 section 4.2.6.4 ApplyFTUnaryNot *)
  fun applyUnaryNot (am : all_matches) : all_matches =
    case am of
      [] => [{includes = [], excludes = [], weight = 1.0}]
    | _ =>
        let
          (* Invert each match's string matches: includes become excludes, excludes become includes,
             distributing over the list of matches *)
          fun invertMatch (m : ft_match) : ft_match list =
            List.map (fn inc => {includes = [], excludes = [inc], weight = #weight m}) (#includes m) @
            List.map (fn exc => {includes = [exc], excludes = [], weight = #weight m}) (#excludes m)
          fun step (m, acc) = combineAnd (acc, invertMatch m)
        in
          case am of
            [] => [{includes = [], excludes = [], weight = 1.0}]
          | [m] =>
              if null (#includes m) andalso null (#excludes m) then []
              else invertMatch m
          | m :: ms =>
              if List.exists (fn x => null (#includes x) andalso null (#excludes x)) am then []
              else List.foldl step (invertMatch m) ms
        end

  (* Mild not: A not in B *)
  fun applyMildNot (a : all_matches, b : all_matches) : all_matches =
    let
      val bSpans = List.concat (List.map #includes b)
      fun overlaps (x : string_match, y : string_match) : bool =
        #startPos x <= #endPos y andalso #startPos y <= #endPos x
      fun keepMatch (m : ft_match) : bool =
        not (List.exists (fn inc =>
          List.exists (fn bs => overlaps (inc, bs)) bSpans) (#includes m))
    in
      List.filter keepMatch a
    end

  (* Apply a single positional filter to AllMatches, respecting BOTH includes and excludes *)
  fun applyPosFilter (evalExpr : expr -> Xdm.seq, totalTokens : int, filter : ft_pos_filter, am : all_matches) : all_matches =
    case filter of
      FTOrdered =>
        let
          fun isOrdered [] = true
            | isOrdered [_] = true
            | isOrdered (a :: (b :: rest)) =
                #endPos a < #startPos b andalso isOrdered (b :: rest)
          fun checkMatch (m : ft_match) : ft_match option =
            if not (isOrdered (#includes m)) then NONE
            else
              (* Keep only excludes that themselves respect the order relative to includes *)
              let
                val incs = #includes m
                val minP = case incs of [] => 0 | h :: _ => #startPos h
                val maxP = case List.rev incs of [] => totalTokens + 1 | t :: _ => #endPos t
                val keptExcs = List.filter (fn exc => #startPos exc >= minP andalso #endPos exc <= maxP) (#excludes m)
              in
                SOME {includes = incs, excludes = keptExcs, weight = #weight m}
              end
        in
          List.mapPartial checkMatch am
        end

    | FTWindow {size = szE, unit} =>
        let
          val winSize : IntInf.int =
            case XPathEval.atomize (evalExpr szE) of
              [a] =>
                (case #value (XdmAtomic.castBuiltin (a, XdmAtomic.Integer)) of
                   XdmAtomic.AInteger n => n
                 | _ => fail ("XPTY0004", "Full Text window size must be an integer", NONE))
            | _ => fail ("XPTY0004", "Full Text window size must be a single integer", NONE)
          val one = IntInf.fromInt 1
          fun checkMatch (m : ft_match) : ft_match option =
            if IntInf.<= (winSize, IntInf.fromInt 0) then NONE
            else
              case #includes m of
                [] => SOME m
              | inc0 :: rest =>
                  let
                    val minS = IntInf.fromInt (List.foldl (fn (x, acc) => Int.min (smStartUnit unit x, acc)) (smStartUnit unit inc0) rest)
                    val maxE = IntInf.fromInt (List.foldl (fn (x, acc) => Int.max (smEndUnit unit x, acc)) (smEndUnit unit inc0) rest)
                    val spanLen = IntInf.+ (IntInf.- (maxE, minS), one)
                  in
                    if IntInf.> (spanLen, winSize) then NONE
                    else if null (#excludes m) then SOME m
                    else
                      (* Exists wStart in [loStart, hiStart] such that window [wStart, wStart + winSize - 1]
                         does NOT contain any exclude in m.excludes. Each exclude forbids [eEnd - winSize + 1, eStart],
                         so testing loStart plus (eStart + 1) for each exclude is exact in O(|excludes|^2). *)
                      let
                        val loStart = IntInf.+ (IntInf.- (maxE, winSize), one)
                        val hiStart = minS
                        fun windowFree (wStart : IntInf.int) : bool =
                          let val wEnd = IntInf.- (IntInf.+ (wStart, winSize), one)
                          in
                            not (List.exists (fn exc =>
                              IntInf.>= (IntInf.fromInt (smStartUnit unit exc), wStart) andalso
                              IntInf.<= (IntInf.fromInt (smEndUnit unit exc), wEnd)) (#excludes m))
                          end
                        val candidates =
                          loStart ::
                          List.mapPartial (fn exc =>
                            let val c = IntInf.fromInt (smStartUnit unit exc + 1)
                            in
                              if IntInf.>= (c, loStart) andalso IntInf.<= (c, hiStart) then SOME c
                              else NONE
                            end) (#excludes m)
                      in
                        if List.exists windowFree candidates then
                          SOME {includes = #includes m, excludes = [], weight = #weight m}
                        else NONE
                      end
                  end
        in
          List.mapPartial checkMatch am
        end

    | FTDistance {range, unit} =>
        let
          val (lo, hiOpt) = evalRangeBounds (evalExpr, range)
          fun unitDist (a : string_match, b : string_match) : int =
            case unit of
              FTWordsUnit => smStartUnit unit b - smEndUnit unit a - 1
            | _ => smStartUnit unit b - smEndUnit unit a
          fun checkMatch (m : ft_match) : ft_match option =
            let
              val sorted = sortStringMatches (#includes m)
              fun adjOk [] = true
                | adjOk [_] = true
                | adjOk (a :: (b :: rest)) =
                    let val dist = unitDist (a, b)
                    in dist >= 0 andalso inRange (dist, lo, hiOpt) andalso adjOk (b :: rest) end
            in
              if not (adjOk sorted) then NONE
              else
                (* Check whether any exclude violates distance with an include *)
                let
                  fun excViolates exc =
                    List.exists (fn inc =>
                      let
                        val d1 = unitDist (inc, exc)
                        val d2 = unitDist (exc, inc)
                      in
                        (d1 >= 0 andalso inRange (d1, lo, hiOpt)) orelse
                        (d2 >= 0 andalso inRange (d2, lo, hiOpt))
                      end) sorted
                in
                  if List.exists excViolates (#excludes m) then NONE
                  else SOME {includes = #includes m, excludes = [], weight = #weight m}
                end
            end
        in
          List.mapPartial checkMatch am
        end

    | FTSameScope unit =>
        let
          fun checkMatch (m : ft_match) : ft_match option =
            case #includes m of
              [] => SOME m
            | inc0 :: rest =>
                let
                  val scopeId = smStartUnit unit inc0
                  val allSame =
                    smEndUnit unit inc0 = scopeId andalso
                    List.all (fn x => smStartUnit unit x = scopeId andalso smEndUnit unit x = scopeId) rest
                in
                  if not allSame then NONE
                  else if List.exists (fn exc => smStartUnit unit exc = scopeId andalso smEndUnit unit exc = scopeId) (#excludes m) then
                    NONE
                  else SOME {includes = #includes m, excludes = [], weight = #weight m}
                end
        in
          List.mapPartial checkMatch am
        end

    | FTDiffScope unit =>
        let
          fun checkMatch (m : ft_match) : ft_match option =
            let
              fun pairwiseDiff [] = true
                | pairwiseDiff (x :: xs) =
                    List.all (fn y => smEndUnit unit x <> smStartUnit unit y andalso smStartUnit unit x <> smEndUnit unit y) xs
                    andalso pairwiseDiff xs
            in
              if not (pairwiseDiff (#includes m)) then NONE
              else
                let
                  val incScopes = #includes m
                  val badExc =
                    List.exists (fn exc =>
                      List.all (fn inc => smEndUnit unit inc <> smStartUnit unit exc andalso smStartUnit unit inc <> smEndUnit unit exc) incScopes)
                      (#excludes m)
                in
                  if badExc then NONE
                  else SOME {includes = #includes m, excludes = [], weight = #weight m}
                end
            end
        in
          List.mapPartial checkMatch am
        end

    | FTAtStart =>
        List.mapPartial (fn m =>
          let
            val incOk =
              case #includes m of
                [] => true
              | xs => List.foldl (fn (x, acc) => Int.min (#startPos x, acc)) (#startPos (hd xs)) xs = 1
          in
            if not incOk then NONE
            else
              let val keptExcs = List.filter (fn exc => #startPos exc = 1) (#excludes m)
              in SOME {includes = #includes m, excludes = keptExcs, weight = #weight m} end
          end) am

    | FTAtEnd =>
        List.mapPartial (fn m =>
          let
            val incOk =
              case #includes m of
                [] => true
              | xs => List.foldl (fn (x, acc) => Int.max (#endPos x, acc)) (#endPos (hd xs)) xs = totalTokens
          in
            if not incOk then NONE
            else
              let val keptExcs = List.filter (fn exc => #endPos exc = totalTokens) (#excludes m)
              in SOME {includes = #includes m, excludes = keptExcs, weight = #weight m} end
          end) am

    | FTEntireContent =>
        List.mapPartial (fn m =>
          let
            fun covers (cur, []) = cur > totalTokens
              | covers (cur, sm :: rest) =
                  #startPos sm <= cur andalso covers (Int.max (cur, #endPos sm + 1), rest)
            val incOk =
              case #includes m of
                [] => true
              | xs => totalTokens > 0 andalso covers (1, sortStringMatches xs)
          in
            if not incOk then NONE
            else
              let val keptExcs = List.filter (fn exc => #startPos exc = 1 andalso #endPos exc = totalTokens) (#excludes m)
              in SOME {includes = #includes m, excludes = keptExcs, weight = #weight m} end
          end) am

  (* ---- Phrase / Word matching against tokenized document ---- *)

  fun matchPhrase (ling : ft_linguistic, opts : eff_opts, toks : token vector, qWords : string list) : all_matches =
    let
      val n = Vector.length toks
      val k = List.length qWords
    in
      if k = 0 orelse n = 0 then []
      else
        let
          val qVec = Vector.fromList qWords
          fun tryFrom i =
            let
              fun step (qi, ti, firstTokOpt, lastTokOpt) =
                if qi >= k then
                  (case (firstTokOpt, lastTokOpt) of
                     (SOME f, SOME l) =>
                       SOME {
                         startPos = #pos f, endPos = #pos l,
                         startSent = #sentence f, endSent = #sentence l,
                         startPara = #paragraph f, endPara = #paragraph l,
                         isContiguous = true
                       }
                   | _ => NONE)
                else if ti >= n then NONE
                else
                  let
                    val qw = Vector.sub (qVec, qi)
                    val tok = Vector.sub (toks, ti)
                  in
                    if isStopWord (opts, qw) then
                      (* Stop word in query matches any single token at ti *)
                      step (qi + 1, ti + 1,
                        case firstTokOpt of NONE => SOME tok | s => s,
                        SOME tok)
                    else if tokenMatchesQuery (ling, opts, #raw tok, qw) then
                      step (qi + 1, ti + 1,
                        case firstTokOpt of NONE => SOME tok | s => s,
                        SOME tok)
                    else NONE
                  end
            in
              step (0, i, NONE, NONE)
            end
          fun scan i acc =
            if i >= n then List.rev acc
            else
              case tryFrom i of
                SOME sm => scan (i + 1) ({includes = [sm], excludes = [], weight = 1.0} :: acc)
              | NONE => scan (i + 1) acc
        in
          scan 0 []
        end
    end

  fun expandThesaurus (ling : ft_linguistic, opts : eff_opts, phrase : string) : string list =
    case #thesaurus opts of
      FTThesaurusNone => [phrase]
    | FTThesaurusDefault =>
        let val syns = #thesaurus ling ("default", phrase)
        in phrase :: syns end
    | FTThesaurusUri {uri, ...} =>
        let val syns = #thesaurus ling (uri, phrase)
        in phrase :: syns end

  (* ---- Evaluate FTSelection returning AllMatches + weighted hit count ---- *)

  fun evalSelection (ling : ft_linguistic, evalExpr : expr -> Xdm.seq, toks : token vector, opts : eff_opts, sel : ft_selection) : all_matches =
    let
      val totalTokens = Vector.length toks
      fun go (curOpts : eff_opts, s : ft_selection) : all_matches =
        case s of
          FTOr ss => List.concat (List.map (fn x => go (curOpts, x)) ss)
        | FTAnd [] => [{includes = [], excludes = [], weight = 1.0}]
        | FTAnd (x :: xs) =>
            List.foldl (fn (y, acc) => combineAnd (acc, go (curOpts, y))) (go (curOpts, x)) xs
        | FTMildNot (a, b) => applyMildNot (go (curOpts, a), go (curOpts, b))
        | FTNot a => applyUnaryNot (go (curOpts, a))
        | FTPosFilter {inner, filters} =>
            let val am0 = go (curOpts, inner)
            in List.foldl (fn (f, cur) => applyPosFilter (evalExpr, totalTokens, f, cur)) am0 filters end
        | FTPrimary {body, weight, options} =>
            let
              val nextOpts = applyMatchOpts (ling, curOpts, options)
              val wVal =
                case weight of
                  NONE => 1.0
                | SOME we =>
                    (case XPathEval.atomize (evalExpr we) of
                       [a] =>
                         let
                           val d = XdmAtomic.castBuiltin (a, XdmAtomic.Double)
                           val r = case #value d of XdmAtomic.ADouble rv => rv | _ => 1.0
                         in
                           if Real.isNan r orelse r < ~1000.0 orelse r > 1000.0 then
                             fail ("FTDY0016", "Full Text weight out of range [-1000, 1000]", NONE)
                           else r
                         end
                     | _ => fail ("XPTY0004", "Full Text weight must be a single numeric value", NONE))
              val rawAm =
                case body of
                  FTGroup inner => go (nextOpts, inner)
                | FTWords {expr, anyAll, times} =>
                    let
                      val strs = List.map XdmAtomic.canonicalString (XPathEval.atomize (evalExpr expr))
                      fun matchOnePhraseStr ps =
                        let
                          val variants = expandThesaurus (ling, nextOpts, ps)
                        in
                          List.concat (List.map (fn v =>
                            matchPhrase (ling, nextOpts, toks, tokenizeQueryWords (v, #wildcards nextOpts))) variants)
                        end
                      val baseAm =
                        case anyAll of
                          FTAny => List.concat (List.map matchOnePhraseStr strs)
                        | FTAll =>
                            (case strs of
                               [] => []
                             | s0 :: ss =>
                                 List.foldl (fn (sx, acc) => combineAnd (acc, matchOnePhraseStr sx))
                                   (matchOnePhraseStr s0) ss)
                        | FTAnyWord =>
                            let
                              val words = List.concat (List.map (fn ps =>
                                List.concat (List.map (fn v => tokenizeQueryWords (v, #wildcards nextOpts))
                                  (expandThesaurus (ling, nextOpts, ps)))) strs)
                            in
                              List.concat (List.map (fn w => matchPhrase (ling, nextOpts, toks, [w])) words)
                            end
                        | FTAllWords =>
                            let
                              val words = List.concat (List.map (fn ps => tokenizeQueryWords (ps, #wildcards nextOpts)) strs)
                            in
                              case words of
                                [] => []
                              | w0 :: ws =>
                                  List.foldl (fn (wx, acc) =>
                                    let
                                      val wVariants = expandThesaurus (ling, nextOpts, wx)
                                      val wAm = List.concat (List.map (fn v =>
                                        matchPhrase (ling, nextOpts, toks, tokenizeQueryWords (v, #wildcards nextOpts))) wVariants)
                                    in combineAnd (acc, wAm) end)
                                    (let val wVariants = expandThesaurus (ling, nextOpts, w0)
                                     in List.concat (List.map (fn v =>
                                       matchPhrase (ling, nextOpts, toks, tokenizeQueryWords (v, #wildcards nextOpts))) wVariants) end)
                                    ws
                            end
                        | FTPhrase =>
                            let
                              val joined = String.concatWith " " strs
                              val variants = expandThesaurus (ling, nextOpts, joined)
                            in
                              List.concat (List.map (fn v =>
                                matchPhrase (ling, nextOpts, toks, tokenizeQueryWords (v, #wildcards nextOpts))) variants)
                            end
                    in
                      case times of
                        NONE => baseAm
                      | SOME r =>
                          let
                            val (lo, hiOpt) = evalRangeBounds (evalExpr, r)
                            val cnt = List.length baseAm
                          in
                            if inRange (cnt, lo, hiOpt) then
                              if cnt = 0 then [{includes = [], excludes = [], weight = 1.0}]
                              else [{includes = List.concat (List.map #includes baseAm),
                                     excludes = List.concat (List.map #excludes baseAm),
                                     weight = 1.0}]
                            else []
                          end
                    end
            in
              List.map (fn m => {includes = #includes m, excludes = #excludes m, weight = #weight m * wVal}) rawAm
            end
    in
      go (opts, sel)
    end

  fun validMatches (am : all_matches) : all_matches =
    List.filter (fn m => null (#excludes m)) am

  (* ---- Public Entry Points: contains text + BM25 relevance scoring ---- *)

  fun evalContainsItem (ling : ft_linguistic, evalExpr : expr -> Xdm.seq, ignoreNodes : Xdm.node list, item : Xdm.item, sel : ft_selection) : bool * real * int =
    let
      val tokList = tokenizeItem (ignoreNodes, item)
      val toks = Vector.fromList tokList
      val dl = Vector.length toks
      val am = evalSelection (ling, evalExpr, toks, defaultEffOpts, sel)
      val valids = validMatches am
    in
      if null valids then (false, 0.0, dl)
      else
        let
          (* Compute weighted term frequency from surviving matches *)
          val weightedTf =
            List.foldl (fn (m, acc) =>
              let val w = Real.abs (#weight m)
              in acc + (if w < 0.001 then 0.001 else w) end) 0.0 valids
        in
          (true, weightedTf, dl)
        end
    end

  (* Okapi BM25 normalized monotonically into (0.0, 1.0] for matches, 0.0 for non-matches *)
  fun bm25Normalize (tf : real, dl : int, avgdl : real, docFreq : int, corpusSize : int) : real =
    if tf <= 0.0 then 0.0
    else
      let
        val k1 = 1.2
        val b = 0.75
        val nR = Real.fromInt (Int.max (1, corpusSize))
        val dfR = Real.fromInt (Int.max (1, docFreq))
        val dlR = Real.fromInt (Int.max (1, dl))
        val avgR = if avgdl <= 0.0 then dlR else avgdl
        val idf = Math.ln (((nR - dfR + 0.5) / (dfR + 0.5)) + 1.0)
        val idfPos = if idf < 0.1 then 0.1 else idf
        val denom = tf + k1 * (1.0 - b + b * (dlR / avgR))
        val raw = idfPos * (tf * (k1 + 1.0)) / denom
        val norm = raw / (raw + 1.0)
      in
        if norm < 0.0 then 0.0
        else if norm > 1.0 then 1.0
        else norm
      end

  fun evalContains (ling : ft_linguistic, evalExpr : expr -> Xdm.seq, sourceItems : Xdm.item list, ignoreNodes : Xdm.node list, sel : ft_selection) : bool * real =
    let
      val evaluated = List.map (fn it => evalContainsItem (ling, evalExpr, ignoreNodes, it, sel)) sourceItems
      val matched = List.filter (fn (ok, _, _) => ok) evaluated
    in
      if null matched then (false, 0.0)
      else
        let
          val n = List.length evaluated
          val df = List.length matched
          val totalLen = List.foldl (fn ((_, _, dl), acc) => acc + dl) 0 evaluated
          val avgdl = Real.fromInt totalLen / Real.fromInt (Int.max (1, n))
          val bestScore =
            List.foldl (fn ((_, tf, dl), best) =>
              Real.max (best, bm25Normalize (tf, dl, avgdl, df, n))) 0.0 matched
        in
          (true, bestScore)
        end
    end
end
