(* Pure Standard ML '97 Hunspell `.aff`/`.dic` morphological spellchecker,
   compound validator, stemmer, analyzer, and ranked suggester
   (docs/plans/lib/nlp.md, M9).

   Implements: HUNSPELL *)
structure Hunspell :> HUNSPELL =
struct
  datatype flag_mode = FlagAscii | FlagLong | FlagNum | FlagUtf8

  datatype cond_atom =
      CondAny
    | CondChar of int
    | CondSet of bool * int vector

  type affix_rule = {
    flag : int,
    flagName : string,
    crossProduct : bool,
    strip : string,
    stripScalars : int,
    append : string,
    appendScalars : int,
    cond : cond_atom vector,
    contFlags : int vector,
    morph : (string * string) list
  }

  datatype rule_quant = QuantOne | QuantStar | QuantOpt

  type compound_rule_atom = {
    flags : int vector,
    quant : rule_quant
  }

  type rep_rule = {
    anchorStart : bool,
    anchorEnd : bool,
    pattern : string,
    replacement : string
  }

  type phone_rule = {
    pattern : string,
    replacement : string
  }

  type dic_entry = {
    word : string,
    flags : int vector,
    morph : (string * string) list
  }

  type break_config = {
    startBreaks : string list,
    endBreaks : string list,
    midBreaks : string list
  }

  type aff_config = {
    flagMode : flag_mode,
    needAffixFlag : int option,
    circumfixFlag : int option,
    forbiddenFlag : int option,
    keepCaseFlag : int option,
    onlyInCompoundFlag : int option,
    noSuggestFlag : int option,
    substandardFlag : int option,
    warnFlag : int option,
    compoundFlag : int option,
    compoundBeginFlag : int option,
    compoundMiddleFlag : int option,
    compoundEndFlag : int option,
    compoundPermitFlag : int option,
    compoundForbidFlag : int option,
    compoundRootFlag : int option,
    tryChars : string list,
    keyGroups : string list,
    wordChars : int vector,
    ignoreChars : int vector,
    iconv : (string * string) list,
    oconv : (string * string) list,
    breaks : break_config,
    reps : rep_rule list,
    maps : string list list,
    phones : phone_rule list,
    compoundMin : int,
    compoundWordMax : int,
    checkCompoundDup : bool,
    checkCompoundRep : bool,
    checkCompoundCase : bool,
    checkCompoundTriple : bool,
    simplifiedTriple : bool,
    fullstrip : bool,
    complexPrefixes : bool,
    checkSharps : bool,
    maxNgramSugs : int,
    maxDiff : int,
    onlyMaxDiff : bool,
    noSplitSugs : bool,
    compoundRules : compound_rule_atom list list,
    pfxByAppend : affix_rule list StringTable.table,
    sfxByAppend : affix_rule list StringTable.table,
    pfxByFlag : affix_rule list IntMap.map,
    sfxByFlag : affix_rule list IntMap.map,
    maxPfxAppendLen : int,
    maxSfxAppendLen : int,
    flagIds : int StringTable.table,
    flagNames : string vector,
    flagAliases : int vector vector,
    morphAliases : (string * string) list vector
  }

  type dict = {
    limits : NlpLimits.t,
    aff : aff_config,
    baseTable : dic_entry list StringTable.table,
    baseWords : string vector,
    extraMap : dic_entry list StringMap.map,
    extraWords : string list
  }

  type morph_analysis = {
    stem : string,
    prefixes : string list,
    suffixes : string list,
    fields : (string * string) list
  }

  (* ---- General helpers ---- *)

  fun dedupStringsPreserve (xs : string list) : string list =
    let
      val seen = StringTable.new (Int.max (8, List.length xs))
      fun go ([], acc) = List.rev acc
        | go (x :: rest, acc) =
            if StringTable.member (seen, x) then go (rest, acc)
            else (StringTable.insert (seen, x, ()); go (rest, x :: acc))
    in
      go (xs, [])
    end

  fun dedupIntsSorted (xs : int list) : int vector =
    let
      val sorted = ListSort.sort Int.compare xs
      fun dedup ([], acc) = List.rev acc
        | dedup ([x], acc) = List.rev (x :: acc)
        | dedup (x :: (rest as y :: _), acc) =
            if x = y then dedup (rest, acc)
            else dedup (rest, x :: acc)
    in
      Vector.fromList (dedup (sorted, []))
    end

  fun hasFlag (vec : int vector, fid : int) : bool =
    let
      val n = Vector.length vec
      fun bsearch (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = (lo + hi) div 2
            val v = Vector.sub (vec, mid)
          in
            if v = fid then true
            else if v < fid then bsearch (mid + 1, hi)
            else bsearch (lo, mid - 1)
          end
    in
      if n <= 6 then
        let
          fun lin i =
            if i >= n then false
            else if Vector.sub (vec, i) = fid then true
            else lin (i + 1)
        in
          lin 0
        end
      else
        bsearch (0, n - 1)
    end

  fun hasOptFlag (vec : int vector, opt : int option) : bool =
    case opt of
      NONE => false
    | SOME fid => hasFlag (vec, fid)

  fun toScalarVec (s : string) : int vector =
    let
      val n = String.size s
      fun isAscii i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) < 128 then isAscii (i + 1)
        else false
    in
      if isAscii 0 then
        Vector.tabulate (n, fn i => Char.ord (String.sub (s, i)))
      else
        Vector.fromList (Utf8.explode s)
    end

  fun scalarCount (s : string) : int =
    let
      val n = String.size s
      fun isAscii i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) < 128 then isAscii (i + 1)
        else false
    in
      if isAscii 0 then n
      else Utf8.size s
    end

  fun scalarSlices (s : string) : string list =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val (_, w) = Utf8.next (s, i)
          in
            go (i + w, String.substring (s, i, w) :: acc)
          end
    in
      go (0, [])
    end

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso String.sub (s, 0) = #"\239"
       andalso String.sub (s, 1) = #"\187"
       andalso String.sub (s, 2) = #"\191"
    then String.extract (s, 3, NONE)
    else s

  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start <= n then List.rev (String.substring (s, start, n - start) :: acc)
          else List.rev acc
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"\n" then
              go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
            else if c = #"\r" then
              let
                val line = String.substring (s, start, i - start)
                val nextStart =
                  if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2
                  else i + 1
              in
                go (nextStart, nextStart, line :: acc)
              end
            else
              go (i + 1, start, acc)
          end
    in
      go (0, 0, [])
    end

  fun isAsciiSpace c = c = #" " orelse c = #"\t"

  fun splitWsTokens (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i =
        if i < n andalso isAsciiSpace (String.sub (s, i)) then skipWs (i + 1)
        else i
      fun scanEnd i =
        if i < n andalso not (isAsciiSpace (String.sub (s, i))) then scanEnd (i + 1)
        else i
      fun go (i, acc) =
        let val st = skipWs i
        in
          if st >= n then List.rev acc
          else
            let val en = scanEnd st
            in go (en, String.substring (s, st, en - st) :: acc) end
        end
    in
      go (0, [])
    end

  fun trimAsciiWs (s : string) : string =
    Ascii.trimWith (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") s

  fun isAllAsciiDigits (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else if Ascii.isDigit (String.sub (s, i)) then go (i + 1)
        else false
    in
      n > 0 andalso go 0
    end

  fun isNegAsciiInt (s : string) : bool =
    String.size s >= 2
    andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"~")
    andalso isAllAsciiDigits (String.extract (s, 1, NONE))

  fun parseNonNegIntWithCat (
    what : string,
    tok : string,
    overflowCat : NlpError.category
  ) : int =
    if isNegAsciiInt tok then
      NlpError.fail (NlpError.Affix, what ^ " must be non-negative: " ^ tok)
    else if not (isAllAsciiDigits tok) then
      NlpError.fail (NlpError.Affix, "invalid integer for " ^ what ^ ": " ^ tok)
    else
      ((case Int.fromString tok of
          SOME n =>
            if n < 0 then NlpError.fail (NlpError.Affix, what ^ " must be non-negative: " ^ tok)
            else n
        | NONE => NlpError.fail (NlpError.Affix, "invalid integer for " ^ what ^ ": " ^ tok))
       handle Overflow =>
         NlpError.fail (overflowCat, what ^ " integer exceeds limit: " ^ tok))

  fun parseNonNegInt (what : string, tok : string) : int =
    parseNonNegIntWithCat (what, tok, NlpError.Affix)

  fun parseCountInt (what : string, tok : string) : int =
    parseNonNegIntWithCat (what, tok, NlpError.LimitExceeded)

  (* ---- Charset resolution (SET directive) ---- *)

  fun resolveEncodingName (raw : string) : Encoding.scheme =
    let
      val upper = Ascii.toUpper (trimAsciiWs raw)
    in
      if upper = "UTF-8" orelse upper = "UTF8" then Encoding.Utf8
      else if upper = "MICROSOFT-CP1250" then Encoding.Windows1250
      else if upper = "MICROSOFT-CP1251" then Encoding.Windows1251
      else if upper = "MICROSOFT-CP1252" then Encoding.Windows1252
      else if upper = "MICROSOFT-CP1253" then Encoding.Windows1253
      else if upper = "MICROSOFT-CP1254" then Encoding.Windows1254
      else if upper = "MICROSOFT-CP1255" then Encoding.Windows1255
      else if upper = "MICROSOFT-CP1256" then Encoding.Windows1256
      else if upper = "MICROSOFT-CP1257" then Encoding.Windows1257
      else if upper = "MICROSOFT-CP1258" then Encoding.Windows1258
      else if upper = "TIS-620" orelse upper = "TIS620" then Encoding.Windows874
      else
        case Encoding.fromName upper of
          SOME sc => sc
        | NONE =>
            (case Encoding.fromWhatwgLabel upper of
               SOME sc => sc
             | NONE =>
                 NlpError.fail (NlpError.Unsupported, "unsupported Hunspell SET encoding: " ^ raw))
    end

  fun sniffAffSet (affBytes : Word8Vector.vector) : Encoding.scheme =
    let
      val n = Word8Vector.length affBytes
      val startOff =
        if n >= 3
           andalso Word8Vector.sub (affBytes, 0) = 0wxEF
           andalso Word8Vector.sub (affBytes, 1) = 0wxBB
           andalso Word8Vector.sub (affBytes, 2) = 0wxBF
        then 3
        else 0
      fun readLine (i : int, acc : char list) : string * int =
        if i >= n then (String.implode (List.rev acc), i)
        else
          let
            val b = Word8.toInt (Word8Vector.sub (affBytes, i))
          in
            if b = 10 then (String.implode (List.rev acc), i + 1)
            else if b = 13 then
              let val nxt = if i + 1 < n andalso Word8Vector.sub (affBytes, i + 1) = 0wx0A then i + 2 else i + 1
              in (String.implode (List.rev acc), nxt) end
            else if b < 128 then readLine (i + 1, Char.chr b :: acc)
            else readLine (i + 1, #"?" :: acc)
          end
      fun scan (i : int, linesChecked : int) : Encoding.scheme =
        if i >= n orelse linesChecked > 64 then Encoding.Iso8859_1
        else
          let
            val (line, nxt) = readLine (i, [])
            val trimmed = trimAsciiWs line
          in
            if trimmed = "" orelse String.isPrefix "#" trimmed then
              scan (nxt, linesChecked + 1)
            else
              case splitWsTokens trimmed of
                kw :: encName :: _ =>
                  if Ascii.toUpper kw = "SET" then resolveEncodingName encName
                  else scan (nxt, linesChecked + 1)
              | _ => scan (nxt, linesChecked + 1)
          end
    in
      scan (startOff, 0)
    end

  (* ---- Flag parsing & interning ---- *)

  fun splitFlags (mode : flag_mode, raw : string) : string list =
    if raw = "" then []
    else
      case mode of
        FlagAscii =>
          List.tabulate (String.size raw, fn i => String.substring (raw, i, 1))
      | FlagLong =>
          let
            val n = String.size raw
            fun go (i, acc) =
              if i >= n then List.rev acc
              else if i + 2 > n then
                NlpError.fail (NlpError.Affix, "odd-length long flag string: " ^ raw)
              else go (i + 2, String.substring (raw, i, 2) :: acc)
          in
            go (0, [])
          end
      | FlagNum =>
          let
            val parts = String.fields (fn c => c = #",") raw
            fun checkPart p =
              if p = "" then
                NlpError.fail (NlpError.Affix, "empty numeric flag in: " ^ raw)
              else if not (isAllAsciiDigits p) then
                NlpError.fail (NlpError.Affix, "invalid numeric flag: " ^ p)
              else
                let
                  val v =
                    (case Int.fromString p of
                       SOME n => n
                     | NONE => NlpError.fail (NlpError.Affix, "invalid numeric flag: " ^ p))
                    handle Overflow =>
                      NlpError.fail (NlpError.Affix, "numeric flag out of range: " ^ p)
                in
                  if v < 0 orelse v > 65535 then
                    NlpError.fail (NlpError.Affix, "numeric flag out of range: " ^ p)
                  else Int.toString v
                end
          in
            List.map checkPart parts
          end
      | FlagUtf8 =>
          let
            val cps = Utf8.explode raw
          in
            List.map Utf8.encode cps
          end

  fun splitFirstSingleFlag (mode : flag_mode, raw : string) : string =
    case splitFlags (mode, raw) of
      [f] => f
    | f :: _ => f
    | [] => NlpError.fail (NlpError.Affix, "missing flag argument")

  (* ---- Escaped slash handling & condition compiler ---- *)

  fun unescapeSlash (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else if i + 1 < n andalso String.sub (s, i) = #"\\" andalso String.sub (s, i + 1) = #"/" then
          (CharBuf.pushChar (buf, #"/"); go (i + 2))
        else
          (CharBuf.pushChar (buf, String.sub (s, i)); go (i + 1))
    in
      go 0
    end

  fun splitAtUnescapedSlash (s : string) : string * string option =
    let
      val n = String.size s
      fun findSlash i =
        if i >= n then NONE
        else if String.sub (s, i) = #"\\" andalso i + 1 < n then findSlash (i + 2)
        else if String.sub (s, i) = #"/" then SOME i
        else findSlash (i + 1)
    in
      case findSlash 0 of
        NONE => (unescapeSlash s, NONE)
      | SOME idx =>
          (unescapeSlash (String.substring (s, 0, idx)),
           SOME (String.extract (s, idx + 1, NONE)))
    end

  fun compileCondition (condStr : string) : cond_atom vector =
    if condStr = "." orelse condStr = "" then Vector.fromList []
    else
      let
        val cps = Vector.fromList (Utf8.explode condStr)
        val n = Vector.length cps
        val lbr = Char.ord #"["
        val rbr = Char.ord #"]"
        val caret = Char.ord #"^"
        val dot = Char.ord #"."
        fun go (i, acc) =
          if i >= n then Vector.fromList (List.rev acc)
          else
            let val c = Vector.sub (cps, i)
            in
              if c = dot then go (i + 1, CondAny :: acc)
              else if c = lbr then
                let
                  val (neg, startIdx) =
                    if i + 1 < n andalso Vector.sub (cps, i + 1) = caret then (true, i + 2)
                    else (false, i + 1)
                  fun scanClose (j, chars) =
                    if j >= n then
                      NlpError.fail (NlpError.Affix, "unclosed character class in condition: " ^ condStr)
                    else if Vector.sub (cps, j) = rbr andalso not (null chars) then
                      (dedupIntsSorted chars, j + 1)
                    else
                      scanClose (j + 1, Vector.sub (cps, j) :: chars)
                  val (setVec, nxt) = scanClose (startIdx, [])
                in
                  go (nxt, CondSet (neg, setVec) :: acc)
                end
              else
                go (i + 1, CondChar c :: acc)
            end
      in
        go (0, [])
      end

  fun atomMatches (atom : cond_atom, cp : int) : bool =
    case atom of
      CondAny => true
    | CondChar c => c = cp
    | CondSet (neg, setVec) =>
        let
          val m = Vector.length setVec
          fun found k =
            if k >= m then false
            else if Vector.sub (setVec, k) = cp then true
            else found (k + 1)
          val inSet = found 0
        in
          if neg then not inSet else inSet
        end

  fun matchSfxCond (cond : cond_atom vector, stem : string) : bool =
    let val m = Vector.length cond
    in
      if m = 0 then true
      else
        let
          val sv = toScalarVec stem
          val n = Vector.length sv
        in
          if n < m then false
          else
            let
              val off = n - m
              fun check k =
                if k >= m then true
                else if atomMatches (Vector.sub (cond, k), Vector.sub (sv, off + k)) then
                  check (k + 1)
                else false
            in
              check 0
            end
        end
    end

  fun matchPfxCond (cond : cond_atom vector, stem : string) : bool =
    let val m = Vector.length cond
    in
      if m = 0 then true
      else
        let
          val sv = toScalarVec stem
          val n = Vector.length sv
        in
          if n < m then false
          else
            let
              fun check k =
                if k >= m then true
                else if atomMatches (Vector.sub (cond, k), Vector.sub (sv, k)) then
                  check (k + 1)
                else false
            in
              check 0
            end
        end
    end

  (* ---- Morphological field parsing ---- *)

  fun isMorphFieldToken (tok : string) : bool =
    let
      val n = String.size tok
    in
      n >= 3
      andalso Ascii.isAlpha (String.sub (tok, 0))
      andalso Ascii.isAlpha (String.sub (tok, 1))
      andalso String.sub (tok, 2) = #":"
    end

  fun parseMorphTokens (toks : string list) : (string * string) list =
    let
      fun go ([], acc) = List.rev acc
        | go (tok :: rest, acc) =
            if String.isPrefix "#" tok then List.rev acc
            else if isMorphFieldToken tok then
              let
                val k = String.substring (tok, 0, 2)
                val v = String.extract (tok, 3, NONE)
              in
                go (rest, (k, v) :: acc)
              end
            else go (rest, acc)
    in
      go (toks, [])
    end

  (* ---- Compound rule pattern compiler ---- *)

  fun parseCompoundRulePattern (
    mode : flag_mode,
    internFlag : string -> int,
    pat : string
  ) : compound_rule_atom list =
    let
      val n = String.size pat
      fun readQuant i =
        if i < n andalso String.sub (pat, i) = #"*" then (QuantStar, i + 1)
        else if i < n andalso String.sub (pat, i) = #"?" then (QuantOpt, i + 1)
        else (QuantOne, i)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else if String.sub (pat, i) = #"(" then
          let
            fun findClose j =
              if j >= n then
                NlpError.fail (NlpError.Affix, "unclosed '(' in COMPOUNDRULE: " ^ pat)
              else if String.sub (pat, j) = #")" then j
              else findClose (j + 1)
            val closeIdx = findClose (i + 1)
            val inner = String.substring (pat, i + 1, closeIdx - i - 1)
            val fnames = splitFlags (mode, inner)
            val fids = dedupIntsSorted (List.map internFlag fnames)
            val (q, nxt) = readQuant (closeIdx + 1)
          in
            go (nxt, {flags = fids, quant = q} :: acc)
          end
        else
          let
            val (fname, nextCharIdx) =
              case mode of
                FlagAscii => (String.substring (pat, i, 1), i + 1)
              | FlagLong =>
                  if i + 2 <= n then (String.substring (pat, i, 2), i + 2)
                  else NlpError.fail (NlpError.Affix, "odd long flag in COMPOUNDRULE: " ^ pat)
              | FlagUtf8 =>
                  let val (_, w) = Utf8.next (pat, i)
                  in (String.substring (pat, i, w), i + w) end
              | FlagNum =>
                  let
                    fun readDigits j =
                      if j < n andalso Ascii.isDigit (String.sub (pat, j)) then readDigits (j + 1)
                      else j
                    val en = readDigits i
                  in
                    if en = i then
                      NlpError.fail (NlpError.Affix, "expected '(' or numeric flag in COMPOUNDRULE: " ^ pat)
                    else
                      (String.substring (pat, i, en - i), en)
                  end
            val fid = internFlag fname
            val (q, nxt) = readQuant nextCharIdx
          in
            go (nxt, {flags = Vector.fromList [fid], quant = q} :: acc)
          end
    in
      go (0, [])
    end

  (* ---- .aff parser ---- *)

  fun parseAff (limits : NlpLimits.t, affText : string) : aff_config =
    let
      val lines = splitLines (stripUtf8Bom affText)
      val flagIds : int StringTable.table = StringTable.new 64
      val flagNamesDyn : string DynArray.t = DynArray.new (64, "")
      fun internFlag (name : string) : int =
        case StringTable.find (flagIds, name) of
          SOME id => id
        | NONE =>
            let
              val id = DynArray.length flagNamesDyn
            in
              DynArray.push (flagNamesDyn, name);
              StringTable.insert (flagIds, name, id);
              id
            end

      val flagModeRef = ref FlagAscii
      val needAffixRef : string option ref = ref NONE
      val circumfixRef : string option ref = ref NONE
      val forbiddenRef : string option ref = ref NONE
      val keepCaseRef : string option ref = ref NONE
      val onlyInCompoundRef : string option ref = ref NONE
      val noSuggestRef : string option ref = ref NONE
      val substandardRef : string option ref = ref NONE
      val warnRef : string option ref = ref NONE
      val compoundFlagRef : string option ref = ref NONE
      val compoundBeginRef : string option ref = ref NONE
      val compoundMiddleRef : string option ref = ref NONE
      val compoundEndRef : string option ref = ref NONE
      val compoundPermitRef : string option ref = ref NONE
      val compoundForbidRef : string option ref = ref NONE
      val compoundRootRef : string option ref = ref NONE

      val tryCharsRef : string list ref = ref []
      val keyGroupsRef : string list ref = ref []
      val wordCharsRef : int vector ref = ref (Vector.fromList [])
      val ignoreCharsRef : int vector ref = ref (Vector.fromList [])
      val iconvRef : (string * string) list ref = ref []
      val oconvRef : (string * string) list ref = ref []
      val breaksOptRef : string list option ref = ref NONE
      val repsRef : rep_rule list ref = ref []
      val mapsRef : string list list ref = ref []
      val phonesRef : phone_rule list ref = ref []
      val compoundRulesRawRef : string list ref = ref []
      val compoundMinRef = ref 3
      val compoundWordMaxRef = ref 16
      val checkCompoundDupRef = ref false
      val checkCompoundRepRef = ref false
      val checkCompoundCaseRef = ref false
      val checkCompoundTripleRef = ref false
      val simplifiedTripleRef = ref false
      val fullstripRef = ref false
      val complexPrefixesRef = ref false
      val checkSharpsRef = ref false
      val maxNgramSugsRef = ref 4
      val maxDiffRef = ref 5
      val onlyMaxDiffRef = ref false
      val noSplitSugsRef = ref false

      val totalRulesRef = ref 0
      fun addRuleCount (what : string, cnt : int) : unit =
        let
          val _ = if cnt < 0 then NlpError.fail (NlpError.Affix, what ^ " count < 0") else ()
          val cap = #maxAffixRules limits
          val cur = !totalRulesRef
        in
          if cnt > cap - cur then
            NlpError.fail (
              NlpError.LimitExceeded,
              "maxAffixRules limit exceeded while adding " ^ what ^ " (" ^ Int.toString cnt ^ ", cap " ^ Int.toString cap ^ ")"
            )
          else
            totalRulesRef := cur + cnt
        end

      val afDyn : int vector DynArray.t = DynArray.new (16, Vector.fromList [])
      val amDyn : (string * string) list DynArray.t = DynArray.new (16, [])

      fun resolveFlagStrAff (rawFlags : string) : int vector =
        if rawFlags = "" then Vector.fromList []
        else if DynArray.length afDyn > 0 then
          if rawFlags = "0" then Vector.fromList []
          else
            let
              val idx = parseNonNegInt ("AF alias index", rawFlags)
            in
              if idx >= 1 andalso idx <= DynArray.length afDyn then
                DynArray.sub (afDyn, idx - 1)
              else
                NlpError.fail (NlpError.Affix, "AF alias index out of range: " ^ rawFlags)
            end
        else
          dedupIntsSorted (List.map internFlag (splitFlags (!flagModeRef, rawFlags)))

      fun resolveMorphTokensAff (toks : string list) : (string * string) list =
        let
          val hasAm = DynArray.length amDyn > 0
          fun go ([], acc) = List.rev acc
            | go (tok :: rest, acc) =
                if String.isPrefix "#" tok then List.rev acc
                else if isMorphFieldToken tok then
                  let
                    val k = String.substring (tok, 0, 2)
                    val v = String.extract (tok, 3, NONE)
                  in
                    go (rest, (k, v) :: acc)
                  end
                else if hasAm andalso isAllAsciiDigits tok then
                  let
                    val idx = parseNonNegInt ("AM alias index", tok)
                  in
                    if idx >= 1 andalso idx <= DynArray.length amDyn then
                      go (rest, List.rev (DynArray.sub (amDyn, idx - 1)) @ acc)
                    else
                      go (rest, acc)
                  end
                else go (rest, acc)
        in
          go (toks, [])
        end

      val pfxRulesRev : affix_rule list ref = ref []
      val sfxRulesRev : affix_rule list ref = ref []

      fun parseMapGroup (g : string) : string list =
        let
          val n = String.size g
          fun go (i, acc) =
            if i >= n then List.rev acc
            else if String.sub (g, i) = #"(" then
              let
                fun findClose j =
                  if j >= n then
                    NlpError.fail (NlpError.Affix, "unclosed '(' in MAP: " ^ g)
                  else if String.sub (g, j) = #")" then j
                  else findClose (j + 1)
                val cIdx = findClose (i + 1)
              in
                go (cIdx + 1, String.substring (g, i + 1, cIdx - i - 1) :: acc)
              end
            else
              let val (_, w) = Utf8.next (g, i)
              in go (i + w, String.substring (g, i, w) :: acc) end
        in
          go (0, [])
        end

      fun parseAffixBody (isSfx : bool, flagStr : string, cross : bool, expected : int, restLines : string list) : string list =
        let
          val fid = internFlag flagStr
          fun loop (remCount : int, ls : string list) : string list =
            if remCount <= 0 then ls
            else
              case ls of
                [] => []
              | rawLine :: tail =>
                  let
                    val line = trimAsciiWs rawLine
                  in
                    if line = "" orelse String.isPrefix "#" line then
                      loop (remCount, tail)
                    else
                      case splitWsTokens line of
                        kw :: ftok :: stripTok :: appendTok :: rest =>
                          let
                            val kwU = Ascii.toUpper kw
                            val expectedKw = if isSfx then "SFX" else "PFX"
                          in
                            if kwU <> expectedKw orelse ftok <> flagStr then
                              (* Tolerate slightly mismatched count in real-world .aff files *)
                              ls
                            else
                              let
                                val (condTok, morphToks) =
                                  case rest of
                                    [] => (".", [])
                                  | c :: m =>
                                      if String.isPrefix "#" c then (".", [])
                                      else (c, m)
                                val strip = if stripTok = "0" then "" else unescapeSlash stripTok
                                val (appBase, contRawOpt) = splitAtUnescapedSlash appendTok
                                val append = if appBase = "0" then "" else appBase
                                val contFlags =
                                  case contRawOpt of
                                    NONE => Vector.fromList []
                                  | SOME cr => resolveFlagStrAff cr
                                val cond = compileCondition condTok
                                val morph = resolveMorphTokensAff morphToks
                                val rule : affix_rule = {
                                  flag = fid,
                                  flagName = flagStr,
                                  crossProduct = cross,
                                  strip = strip,
                                  stripScalars = scalarCount strip,
                                  append = append,
                                  appendScalars = scalarCount append,
                                  cond = cond,
                                  contFlags = contFlags,
                                  morph = morph
                                }
                              in
                                if isSfx then sfxRulesRev := rule :: !sfxRulesRev
                                else pfxRulesRev := rule :: !pfxRulesRev;
                                loop (remCount - 1, tail)
                              end
                          end
                      | _ =>
                          NlpError.fail (NlpError.Affix, "malformed affix rule line: " ^ line)
                  end
        in
          loop (expected, restLines)
        end

      fun parseBlock (kw : string, count : int, restLines : string list, onItem : string list -> unit) : string list =
        let
          fun loop (rem : int, ls : string list) : string list =
            if rem <= 0 then ls
            else
              case ls of
                [] => []
              | rawLine :: tail =>
                  let val line = trimAsciiWs rawLine
                  in
                    if line = "" orelse String.isPrefix "#" line then
                      loop (rem, tail)
                    else
                      case splitWsTokens line of
                        k :: args =>
                          if Ascii.toUpper k <> kw then ls
                          else (onItem args; loop (rem - 1, tail))
                      | [] => loop (rem, tail)
                  end
        in
          loop (count, restLines)
        end

      fun parseLines ([] : string list) : unit = ()
        | parseLines (rawLine :: tail) =
            let
              val line = trimAsciiWs rawLine
            in
              if line = "" orelse String.isPrefix "#" line then parseLines tail
              else
                case splitWsTokens line of
                  [] => parseLines tail
                | kw :: args =>
                    let
                      val kwU = Ascii.toUpper kw
                    in
                      case kwU of
                        "SET" => parseLines tail
                      | "FLAG" =>
                          (case args of
                             m :: _ =>
                               let val mu = Ascii.toUpper m
                               in
                                 if mu = "LONG" then flagModeRef := FlagLong
                                 else if mu = "NUM" then flagModeRef := FlagNum
                                 else if mu = "UTF-8" orelse mu = "UTF8" then flagModeRef := FlagUtf8
                                 else if mu = "ASCII" orelse mu = "DEFAULT" then flagModeRef := FlagAscii
                                 else NlpError.fail (NlpError.Affix, "unknown FLAG mode: " ^ m)
                               end
                           | [] => NlpError.fail (NlpError.Affix, "missing FLAG value");
                           parseLines tail)
                      | "TRY" =>
                          (case args of
                             t :: _ => tryCharsRef := scalarSlices t
                           | [] => ();
                           parseLines tail)
                      | "KEY" =>
                          (case args of
                             k :: _ => keyGroupsRef := String.fields (fn c => c = #"|") k
                           | [] => ();
                           parseLines tail)
                      | "WORDCHARS" =>
                          (case args of
                             w :: _ => wordCharsRef := toScalarVec w
                           | [] => ();
                           parseLines tail)
                      | "IGNORE" =>
                          (case args of
                             ig :: _ => ignoreCharsRef := toScalarVec ig
                           | [] => ();
                           parseLines tail)
                      | "NOSUGGEST" =>
                          (case args of f :: _ => noSuggestRef := SOME f | [] => (); parseLines tail)
                      | "FORBIDDENWORD" =>
                          (case args of f :: _ => forbiddenRef := SOME f | [] => (); parseLines tail)
                      | "NEEDAFFIX" =>
                          (case args of f :: _ => needAffixRef := SOME f | [] => (); parseLines tail)
                      | "PSEUDOROOT" =>
                          (case args of f :: _ => needAffixRef := SOME f | [] => (); parseLines tail)
                      | "CIRCUMFIX" =>
                          (case args of f :: _ => circumfixRef := SOME f | [] => (); parseLines tail)
                      | "KEEPCASE" =>
                          (case args of f :: _ => keepCaseRef := SOME f | [] => (); parseLines tail)
                      | "ONLYINCOMPOUND" =>
                          (case args of f :: _ => onlyInCompoundRef := SOME f | [] => (); parseLines tail)
                      | "SUBSTANDARD" =>
                          (case args of f :: _ => substandardRef := SOME f | [] => (); parseLines tail)
                      | "WARN" =>
                          (case args of f :: _ => warnRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDFLAG" =>
                          (case args of f :: _ => compoundFlagRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDBEGIN" =>
                          (case args of f :: _ => compoundBeginRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDMIDDLE" =>
                          (case args of f :: _ => compoundMiddleRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDEND" =>
                          (case args of f :: _ => compoundEndRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDPERMITFLAG" =>
                          (case args of f :: _ => compoundPermitRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDFORBIDFLAG" =>
                          (case args of f :: _ => compoundForbidRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDROOT" =>
                          (case args of f :: _ => compoundRootRef := SOME f | [] => (); parseLines tail)
                      | "COMPOUNDMIN" =>
                          (case args of
                             c :: _ =>
                               let val v = parseNonNegInt ("COMPOUNDMIN", c)
                               in
                                 if v < 1 then
                                   NlpError.fail (NlpError.Affix, "COMPOUNDMIN must be >= 1")
                                 else compoundMinRef := v
                               end
                           | [] => ();
                           parseLines tail)
                      | "COMPOUNDWORDMAX" =>
                          (case args of
                             c :: _ => compoundWordMaxRef := Int.max (1, parseNonNegInt ("COMPOUNDWORDMAX", c))
                           | [] => ();
                           parseLines tail)
                      | "CHECKCOMPOUNDDUP" => (checkCompoundDupRef := true; parseLines tail)
                      | "CHECKCOMPOUNDREP" => (checkCompoundRepRef := true; parseLines tail)
                      | "CHECKCOMPOUNDCASE" => (checkCompoundCaseRef := true; parseLines tail)
                      | "CHECKCOMPOUNDTRIPLE" => (checkCompoundTripleRef := true; parseLines tail)
                      | "SIMPLIFIEDTRIPLE" => (simplifiedTripleRef := true; parseLines tail)
                      | "FULLSTRIP" => (fullstripRef := true; parseLines tail)
                      | "COMPLEXPREFIXES" => (complexPrefixesRef := true; parseLines tail)
                      | "CHECKSHARPS" => (checkSharpsRef := true; parseLines tail)
                      | "ONLYMAXDIFF" => (onlyMaxDiffRef := true; parseLines tail)
                      | "NOSPLITSUGS" => (noSplitSugsRef := true; parseLines tail)
                      | "MAXNGRAMSUGS" =>
                          (case args of c :: _ => maxNgramSugsRef := parseNonNegInt ("MAXNGRAMSUGS", c) | [] => ();
                           parseLines tail)
                      | "MAXDIFF" =>
                          (case args of c :: _ => maxDiffRef := parseNonNegInt ("MAXDIFF", c) | [] => ();
                           parseLines tail)
                      | "AF" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("AF", cntTok)
                                 val () = addRuleCount ("AF", cnt)
                                 val rem = parseBlock ("AF", cnt, tail, fn a =>
                                   case a of
                                     flTok :: _ =>
                                       if flTok = "0" orelse String.isPrefix "#" flTok then
                                         DynArray.push (afDyn, Vector.fromList [])
                                       else
                                         let
                                           val fids = dedupIntsSorted (List.map internFlag (splitFlags (!flagModeRef, flTok)))
                                         in
                                           DynArray.push (afDyn, fids)
                                         end
                                   | [] => DynArray.push (afDyn, Vector.fromList []))
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "AM" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("AM", cntTok)
                                 val () = addRuleCount ("AM", cnt)
                                 val rem = parseBlock ("AM", cnt, tail, fn a =>
                                   DynArray.push (amDyn, parseMorphTokens a))
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "PFX" =>
                          (case args of
                             f :: crossTok :: cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("PFX", cntTok)
                                 val () = addRuleCount ("PFX", cnt)
                                 val cross = Ascii.toUpper crossTok = "Y"
                                 val rem = parseAffixBody (false, f, cross, cnt, tail)
                               in
                                 parseLines rem
                               end
                           | _ => NlpError.fail (NlpError.Affix, "malformed PFX header: " ^ line))
                      | "SFX" =>
                          (case args of
                             f :: crossTok :: cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("SFX", cntTok)
                                 val () = addRuleCount ("SFX", cnt)
                                 val cross = Ascii.toUpper crossTok = "Y"
                                 val rem = parseAffixBody (true, f, cross, cnt, tail)
                               in
                                 parseLines rem
                               end
                           | _ => NlpError.fail (NlpError.Affix, "malformed SFX header: " ^ line))
                      | "ICONV" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("ICONV", cntTok)
                                 val () = addRuleCount ("ICONV", cnt)
                                 val rem = parseBlock ("ICONV", cnt, tail, fn a =>
                                   case a of
                                     from :: to :: _ =>
                                       iconvRef := (from, if to = "0" then "" else to) :: !iconvRef
                                   | [from] => iconvRef := (from, "") :: !iconvRef
                                   | [] => ())
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "OCONV" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("OCONV", cntTok)
                                 val () = addRuleCount ("OCONV", cnt)
                                 val rem = parseBlock ("OCONV", cnt, tail, fn a =>
                                   case a of
                                     from :: to :: _ =>
                                       oconvRef := (from, if to = "0" then "" else to) :: !oconvRef
                                   | [from] => oconvRef := (from, "") :: !oconvRef
                                   | [] => ())
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "BREAK" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("BREAK", cntTok)
                                 val () = addRuleCount ("BREAK", cnt)
                                 val items : string list ref = ref []
                                 val rem = parseBlock ("BREAK", cnt, tail, fn a =>
                                   case a of
                                     b :: _ => items := b :: !items
                                   | [] => ())
                               in
                                 breaksOptRef := SOME (List.rev (!items));
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "REP" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("REP", cntTok)
                                 val () = addRuleCount ("REP", cnt)
                                 val rem = parseBlock ("REP", cnt, tail, fn a =>
                                   case a of
                                     patRaw :: repRaw :: _ =>
                                       let
                                         val aStart = String.isPrefix "^" patRaw
                                         val p1 = if aStart then String.extract (patRaw, 1, NONE) else patRaw
                                         val aEnd = String.isSuffix "$" p1
                                         val p2 = if aEnd then String.substring (p1, 0, String.size p1 - 1) else p1
                                         val repFixed =
                                           String.map (fn c => if c = #"_" then #" " else c) repRaw
                                       in
                                         repsRef := {anchorStart = aStart, anchorEnd = aEnd,
                                                     pattern = p2, replacement = repFixed} :: !repsRef
                                       end
                                   | _ => ())
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "MAP" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("MAP", cntTok)
                                 val () = addRuleCount ("MAP", cnt)
                                 val rem = parseBlock ("MAP", cnt, tail, fn a =>
                                   case a of
                                     g :: _ => mapsRef := parseMapGroup g :: !mapsRef
                                   | [] => ())
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "PHONE" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("PHONE", cntTok)
                                 val () = addRuleCount ("PHONE", cnt)
                                 val rem = parseBlock ("PHONE", cnt, tail, fn a =>
                                   case a of
                                     pat :: rep :: _ =>
                                       phonesRef := {pattern = pat, replacement = if rep = "_" then "" else rep} :: !phonesRef
                                   | [pat] =>
                                       phonesRef := {pattern = pat, replacement = ""} :: !phonesRef
                                   | [] => ())
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | "COMPOUNDRULE" =>
                          (case args of
                             cntTok :: _ =>
                               let
                                 val cnt = parseCountInt ("COMPOUNDRULE", cntTok)
                                 val () = addRuleCount ("COMPOUNDRULE", cnt)
                                 val rem = parseBlock ("COMPOUNDRULE", cnt, tail, fn a =>
                                   case a of
                                     pat :: _ => compoundRulesRawRef := pat :: !compoundRulesRawRef
                                   | [] => ())
                               in
                                 parseLines rem
                               end
                           | [] => parseLines tail)
                      | _ =>
                          (* Ignore informational directives like NAME, LANG, VERSION, HOME, etc. *)
                          parseLines tail
                    end
            end

      val () = parseLines lines

      fun optFlag (r : string option ref) : int option =
        case !r of
          NONE => NONE
        | SOME raw => SOME (internFlag (splitFirstSingleFlag (!flagModeRef, raw)))

      val needAffixFlag = optFlag needAffixRef
      val circumfixFlag = optFlag circumfixRef
      val forbiddenFlag = optFlag forbiddenRef
      val keepCaseFlag = optFlag keepCaseRef
      val onlyInCompoundFlag = optFlag onlyInCompoundRef
      val noSuggestFlag = optFlag noSuggestRef
      val substandardFlag = optFlag substandardRef
      val warnFlag = optFlag warnRef
      val compoundFlag = optFlag compoundFlagRef
      val compoundBeginFlag = optFlag compoundBeginRef
      val compoundMiddleFlag = optFlag compoundMiddleRef
      val compoundEndFlag = optFlag compoundEndRef
      val compoundPermitFlag = optFlag compoundPermitRef
      val compoundForbidFlag = optFlag compoundForbidRef
      val compoundRootFlag = optFlag compoundRootRef

      val compoundRules =
        List.map (fn p => parseCompoundRulePattern (!flagModeRef, internFlag, p))
          (List.rev (!compoundRulesRawRef))

      val breaksList =
        case !breaksOptRef of
          SOME xs => xs
        | NONE => ["-", "^-", "-$"]

      val breaks : break_config =
        let
          fun splitBreaks ([], st, en, mid) =
                {startBreaks = List.rev st, endBreaks = List.rev en, midBreaks = List.rev mid}
            | splitBreaks (b :: bs, st, en, mid) =
                if b = "" then splitBreaks (bs, st, en, mid)
                else if String.isPrefix "^" b then
                  splitBreaks (bs, String.extract (b, 1, NONE) :: st, en, mid)
                else if String.isSuffix "$" b then
                  splitBreaks (bs, st, String.substring (b, 0, String.size b - 1) :: en, mid)
                else
                  splitBreaks (bs, st, en, b :: mid)
        in
          splitBreaks (breaksList, [], [], [])
        end

      val pfxList = List.rev (!pfxRulesRev)
      val sfxList = List.rev (!sfxRulesRev)
      val pfxByAppend = StringTable.new (Int.max (16, List.length pfxList))
      val sfxByAppend = StringTable.new (Int.max (16, List.length sfxList))
      val maxPfxLen = ref 0
      val maxSfxLen = ref 0
      val pfxByFlag = ref (IntMap.empty : affix_rule list IntMap.map)
      val sfxByFlag = ref (IntMap.empty : affix_rule list IntMap.map)

      val () = List.app (fn r =>
        let
          val app = #append r
          val alen = String.size app
          val cur = case StringTable.find (pfxByAppend, app) of SOME xs => xs | NONE => []
          val fl = case IntMap.find (!pfxByFlag, #flag r) of SOME xs => xs | NONE => []
        in
          if alen > !maxPfxLen then maxPfxLen := alen else ();
          StringTable.insert (pfxByAppend, app, r :: cur);
          pfxByFlag := IntMap.insert (!pfxByFlag, #flag r, r :: fl)
        end) pfxList

      val () = List.app (fn r =>
        let
          val app = #append r
          val alen = String.size app
          val cur = case StringTable.find (sfxByAppend, app) of SOME xs => xs | NONE => []
          val fl = case IntMap.find (!sfxByFlag, #flag r) of SOME xs => xs | NONE => []
        in
          if alen > !maxSfxLen then maxSfxLen := alen else ();
          StringTable.insert (sfxByAppend, app, r :: cur);
          sfxByFlag := IntMap.insert (!sfxByFlag, #flag r, r :: fl)
        end) sfxList
    in
      {
        flagMode = !flagModeRef,
        needAffixFlag = needAffixFlag,
        circumfixFlag = circumfixFlag,
        forbiddenFlag = forbiddenFlag,
        keepCaseFlag = keepCaseFlag,
        onlyInCompoundFlag = onlyInCompoundFlag,
        noSuggestFlag = noSuggestFlag,
        substandardFlag = substandardFlag,
        warnFlag = warnFlag,
        compoundFlag = compoundFlag,
        compoundBeginFlag = compoundBeginFlag,
        compoundMiddleFlag = compoundMiddleFlag,
        compoundEndFlag = compoundEndFlag,
        compoundPermitFlag = compoundPermitFlag,
        compoundForbidFlag = compoundForbidFlag,
        compoundRootFlag = compoundRootFlag,
        tryChars = !tryCharsRef,
        keyGroups = !keyGroupsRef,
        wordChars = !wordCharsRef,
        ignoreChars = !ignoreCharsRef,
        iconv =
          ListSort.sort (fn ((a, _), (b, _)) => Int.compare (String.size b, String.size a))
            (List.rev (!iconvRef)),
        oconv =
          ListSort.sort (fn ((a, _), (b, _)) => Int.compare (String.size b, String.size a))
            (List.rev (!oconvRef)),
        breaks = breaks,
        reps = List.rev (!repsRef),
        maps = List.rev (!mapsRef),
        phones = List.rev (!phonesRef),
        compoundMin = !compoundMinRef,
        compoundWordMax = !compoundWordMaxRef,
        checkCompoundDup = !checkCompoundDupRef,
        checkCompoundRep = !checkCompoundRepRef,
        checkCompoundCase = !checkCompoundCaseRef,
        checkCompoundTriple = !checkCompoundTripleRef,
        simplifiedTriple = !simplifiedTripleRef,
        fullstrip = !fullstripRef,
        complexPrefixes = !complexPrefixesRef,
        checkSharps = !checkSharpsRef,
        maxNgramSugs = !maxNgramSugsRef,
        maxDiff = !maxDiffRef,
        onlyMaxDiff = !onlyMaxDiffRef,
        noSplitSugs = !noSplitSugsRef,
        compoundRules = compoundRules,
        pfxByAppend = pfxByAppend,
        sfxByAppend = sfxByAppend,
        pfxByFlag = !pfxByFlag,
        sfxByFlag = !sfxByFlag,
        maxPfxAppendLen = !maxPfxLen,
        maxSfxAppendLen = !maxSfxLen,
        flagIds = flagIds,
        flagNames = DynArray.toVector flagNamesDyn,
        flagAliases = DynArray.toVector afDyn,
        morphAliases = DynArray.toVector amDyn
      }
    end

  (* ---- IGNORE & ICONV / OCONV ---- *)

  fun stripIgnored (ignoreVec : int vector, s : string) : string =
    if Vector.length ignoreVec = 0 then s
    else
      let
        val m = Vector.length ignoreVec
        fun isIgnored cp =
          let
            fun go k =
              if k >= m then false
              else if Vector.sub (ignoreVec, k) = cp then true
              else go (k + 1)
          in
            go 0
          end
        val cps = Utf8.explode s
        val kept = List.filter (fn cp => not (isIgnored cp)) cps
      in
        Utf8.implode kept
      end

  fun applyConv (rules : (string * string) list, s : string) : string =
    if null rules then s
    else
      let
        val n = String.size s
        val buf = CharBuf.new n
        fun tryRules (i, []) = NONE
          | tryRules (i, (from, to) :: rest) =
              let val flen = String.size from
              in
                if flen > 0 andalso i + flen <= n
                   andalso String.substring (s, i, flen) = from
                then SOME (to, flen)
                else tryRules (i, rest)
              end
        fun go i =
          if i >= n then CharBuf.toString buf
          else
            case tryRules (i, rules) of
              SOME (to, flen) => (CharBuf.pushString (buf, to); go (i + flen))
            | NONE => (CharBuf.pushChar (buf, String.sub (s, i)); go (i + 1))
      in
        go 0
      end

  (* ---- .dic parser ---- *)

  fun internFlagExistingOrNew (
    flagIds : int StringTable.table,
    name : string
  ) : int option =
    StringTable.find (flagIds, name)

  fun parseDic (
    limits : NlpLimits.t,
    aff : aff_config,
    dicText : string
  ) : dic_entry list StringTable.table * string vector =
    let
      val cleanText = stripUtf8Bom dicText
      val n = String.size cleanText
      fun readLineEnd i =
        if i >= n then (i, i)
        else
          let val c = String.sub (cleanText, i)
          in
            if c = #"\n" then (i, i + 1)
            else if c = #"\r" then
              (i, if i + 1 < n andalso String.sub (cleanText, i + 1) = #"\n" then i + 2 else i + 1)
            else readLineEnd (i + 1)
          end
      fun firstNonEmptyLine pos =
        if pos >= n then ("", pos)
        else
          let
            val (lineEnd, nextPos) = readLineEnd pos
            val line = trimAsciiWs (String.substring (cleanText, pos, lineEnd - pos))
          in
            if line = "" then firstNonEmptyLine nextPos
            else (line, nextPos)
          end
      val (headerLine, startPos) = firstNonEmptyLine 0
      val (declaredCap, dataStartPos) =
        if headerLine = "" then (0, startPos)
        else
          let
            val firstTok = hd (splitWsTokens headerLine)
          in
            if isNegAsciiInt firstTok then
              NlpError.fail (NlpError.Format, "negative Hunspell .dic word count")
            else if isAllAsciiDigits firstTok then
              let
                val cnt =
                  (case Int.fromString firstTok of
                     SOME v => v
                   | NONE => NlpError.fail (NlpError.Format, "invalid Hunspell .dic word count"))
                  handle Overflow =>
                    NlpError.fail (NlpError.LimitExceeded, "Hunspell .dic word count exceeds limit: " ^ firstTok)
              in
                NlpLimits.checkCap ("maxVocabSize", #maxVocabSize limits, cnt);
                (cnt, startPos)
              end
            else
              (* Some minimal synthetic dictionaries omit the count line; treat as entry *)
              (16, 0)
          end

      val table = StringTable.new (Int.max (64, Int.min (declaredCap, #maxVocabSize limits)))
      val wordsDyn = DynArray.new (Int.max (16, Int.min (declaredCap, 4096)), "")
      val entryCount = ref 0
      val afAliases = #flagAliases aff
      val amAliases = #morphAliases aff
      val hasAf = Vector.length afAliases > 0
      val hasAm = Vector.length amAliases > 0

      fun resolveDicMorph (toks : string list) : (string * string) list =
        let
          fun go ([], acc) = List.rev acc
            | go (tok :: rest, acc) =
                if String.isPrefix "#" tok then List.rev acc
                else if isMorphFieldToken tok then
                  let
                    val k = String.substring (tok, 0, 2)
                    val v = String.extract (tok, 3, NONE)
                  in
                    go (rest, (k, v) :: acc)
                  end
                else if hasAm andalso isAllAsciiDigits tok then
                  let
                    val idx = parseNonNegInt ("AM alias index", tok)
                  in
                    if idx >= 1 andalso idx <= Vector.length amAliases then
                      go (rest, List.rev (Vector.sub (amAliases, idx - 1)) @ acc)
                    else go (rest, acc)
                  end
                else go (rest, acc)
        in
          go (toks, [])
        end

      fun isDicMorphOrCommentTok (tok : string) : bool =
        String.isPrefix "#" tok
        orelse isMorphFieldToken tok
        orelse (hasAm andalso isAllAsciiDigits tok)

      fun splitDicLine (line : string) : string * (string * string) list =
        let
          val len = String.size line
          fun findTab i =
            if i >= len then NONE
            else if String.sub (line, i) = #"\t" then SOME i
            else findTab (i + 1)
        in
          case findTab 0 of
            SOME ti =>
              let
                val headPart = trimAsciiWs (String.substring (line, 0, ti))
                val tailPart = String.extract (line, ti + 1, NONE)
              in
                (headPart, resolveDicMorph (splitWsTokens tailPart))
              end
          | NONE =>
              let
                fun skipWs i =
                  if i < len andalso isAsciiSpace (String.sub (line, i)) then skipWs (i + 1) else i
                fun scanEnd i =
                  if i < len andalso not (isAsciiSpace (String.sub (line, i))) then scanEnd (i + 1) else i
                val firstSt = skipWs 0
              in
                if firstSt >= len then ("", [])
                else
                  let
                    val firstEn = scanEnd firstSt
                    fun findMorphStart pos =
                      let val st = skipWs pos
                      in
                        if st >= len then NONE
                        else
                          let
                            val en = scanEnd st
                            val tok = String.substring (line, st, en - st)
                          in
                            if isDicMorphOrCommentTok tok then SOME st
                            else findMorphStart en
                          end
                      end
                  in
                    case findMorphStart firstEn of
                      NONE => (trimAsciiWs line, [])
                    | SOME mStart =>
                        let
                          val headPart = trimAsciiWs (String.substring (line, 0, mStart))
                          val tailPart = String.extract (line, mStart, NONE)
                        in
                          (headPart, resolveDicMorph (splitWsTokens tailPart))
                        end
                  end
              end
        end

      fun scanEntries pos =
        if pos >= n then ()
        else
          let
            val (lineEnd, nextPos) = readLineEnd pos
            val rawLine = String.substring (cleanText, pos, lineEnd - pos)
            val line =
              Ascii.trimWith (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") rawLine
          in
            if line = "" then scanEntries nextPos
            else
              let
                val _ = entryCount := !entryCount + 1
                val () = NlpLimits.checkCap ("maxVocabSize", #maxVocabSize limits, !entryCount)
                val (wfPart, morph) = splitDicLine line
                val (rawWord, flagsOpt) = splitAtUnescapedSlash wfPart
                val word = stripIgnored (#ignoreChars aff, rawWord)
                val fids =
                  case flagsOpt of
                    NONE => Vector.fromList []
                  | SOME fstr =>
                      if hasAf then
                        if fstr = "" orelse fstr = "0" then Vector.fromList []
                        else
                          let val idx = parseNonNegInt ("AF alias index", fstr)
                          in
                            if idx >= 1 andalso idx <= Vector.length afAliases then
                              Vector.sub (afAliases, idx - 1)
                            else
                              NlpError.fail (NlpError.Affix, "AF alias index out of range in .dic: " ^ fstr)
                          end
                      else
                        let
                          val fnames = splitFlags (#flagMode aff, fstr)
                          val mapped = List.mapPartial (fn nm => internFlagExistingOrNew (#flagIds aff, nm)) fnames
                        in
                          dedupIntsSorted mapped
                        end
                val entry : dic_entry = {word = word, flags = fids, morph = morph}
              in
                (case StringTable.find (table, word) of
                   SOME existing => StringTable.insert (table, word, entry :: existing)
                 | NONE =>
                     (StringTable.insert (table, word, [entry]);
                      DynArray.push (wordsDyn, word)));
                scanEntries nextPos
              end
          end

      val () = scanEntries dataStartPos
    in
      (table, DynArray.toVector wordsDyn)
    end

  (* ---- Public constructors ---- *)

  fun loadStrings {limits : NlpLimits.t, aff : string, dic : string} : dict =
    let
      val () = NlpLimits.validate limits
      val () = NlpLimits.checkCap ("maxInputBytes", #maxInputBytes limits, String.size aff)
      val () = NlpLimits.checkCap ("maxInputBytes", #maxInputBytes limits, String.size dic)
      val affCfg = parseAff (limits, aff)
      val (baseTable, baseWords) = parseDic (limits, affCfg, dic)
    in
      {
        limits = limits,
        aff = affCfg,
        baseTable = baseTable,
        baseWords = baseWords,
        extraMap = StringMap.empty,
        extraWords = []
      }
    end

  fun isGzipBytes (bs : Word8Vector.vector) : bool =
    Word8Vector.length bs >= 2
    andalso Word8Vector.sub (bs, 0) = 0wx1F
    andalso Word8Vector.sub (bs, 1) = 0wx8B

  fun readMaybeCompressed (limits : NlpLimits.t, path : string) : Word8Vector.vector =
    let
      val maxRead = IntInf.fromInt (Int.max (#maxInputBytes limits, #maxDecompressedBytes limits))
      val raw = FileIo.readBytesBounded (maxRead, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          NlpError.fail (NlpError.LimitExceeded,
            "file exceeds byte limit " ^ IntInf.toString limit ^ ": " ^ path)
        | IO.Io {name, ...} =>
          NlpError.fail (NlpError.Format, "cannot read Hunspell file: " ^ name)
    in
      if isGzipBytes raw orelse String.isSuffix ".gz" path then
        (Gzip.decompressWithLimit (SOME (#maxDecompressedBytes limits)) raw
         handle Deflate.CompressError {code, message, ...} =>
           if code = "OUTPUT-LIMIT" then
             NlpError.fail (NlpError.LimitExceeded, "decompressed Hunspell file exceeds maxDecompressedBytes: " ^ path)
           else
             NlpError.fail (NlpError.Format, "invalid gzip Hunspell file (" ^ path ^ "): " ^ message))
      else
        (NlpLimits.checkCap ("maxInputBytes", #maxInputBytes limits, Word8Vector.length raw);
         raw)
    end

  fun decodeDicOrAffBytes (scheme : Encoding.scheme, bytes : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length bytes
      val sl =
        if scheme = Encoding.Utf8 andalso n >= 3
           andalso Word8Vector.sub (bytes, 0) = 0wxEF
           andalso Word8Vector.sub (bytes, 1) = 0wxBB
           andalso Word8Vector.sub (bytes, 2) = 0wxBF
        then Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 3, NONE))
        else bytes
    in
      Encoding.decodeBytes (scheme, sl)
      handle Encoding.EncodingError {offset, message, ...} =>
        NlpError.fail (
          NlpError.Utf8,
          "charset decoding error at byte " ^ Int.toString offset ^ ": " ^ message
        )
    end

  fun loadFiles {limits : NlpLimits.t, affPath : string, dicPath : string} : dict =
    let
      val () = NlpLimits.validate limits
      val affBytes = readMaybeCompressed (limits, affPath)
      val dicBytes = readMaybeCompressed (limits, dicPath)
      val scheme = sniffAffSet affBytes
      val affText = decodeDicOrAffBytes (scheme, affBytes)
      val dicText = decodeDicOrAffBytes (scheme, dicBytes)
      val affCfg = parseAff (limits, affText)
      val (baseTable, baseWords) = parseDic (limits, affCfg, dicText)
    in
      {
        limits = limits,
        aff = affCfg,
        baseTable = baseTable,
        baseWords = baseWords,
        extraMap = StringMap.empty,
        extraWords = []
      }
    end

  fun lookupEntries (d : dict, word : string) : dic_entry list =
    let
      val fromBase = case StringTable.find (#baseTable d, word) of SOME xs => xs | NONE => []
      val fromExtra = case StringMap.find (#extraMap d, word) of SOME xs => xs | NONE => []
    in
      fromExtra @ fromBase
    end

  fun addWord (d : dict, rawWord : string) : dict =
    let
      val word = stripIgnored (#ignoreChars (#aff d), applyConv (#iconv (#aff d), rawWord))
      val entry : dic_entry = {word = word, flags = Vector.fromList [], morph = []}
      val prev = case StringMap.find (#extraMap d, word) of SOME xs => xs | NONE => []
    in
      {
        limits = #limits d,
        aff = #aff d,
        baseTable = #baseTable d,
        baseWords = #baseWords d,
        extraMap = StringMap.insert (#extraMap d, word, entry :: prev),
        extraWords = word :: #extraWords d
      }
    end

  fun addWordWithAffix (d : dict, rawWord : string, rawExample : string) : dict =
    let
      val aff = #aff d
      val word = stripIgnored (#ignoreChars aff, applyConv (#iconv aff, rawWord))
      val ex = stripIgnored (#ignoreChars aff, applyConv (#iconv aff, rawExample))
      val exEntries =
        case lookupEntries (d, ex) of
          [] => lookupEntries (d, CaseFold.toLowerString ex)
        | xs => xs
    in
      case exEntries of
        [] => NlpError.fail (NlpError.Vocab, "addWordWithAffix example not in dictionary: " ^ rawExample)
      | _ =>
          let
            val forb = #forbiddenFlag aff
            val newEntries =
              List.map (fn e =>
                let
                  val fl = Vector.foldr (fn (fid, acc) =>
                    if SOME fid = forb then acc else fid :: acc) [] (#flags e)
                in
                  {word = word, flags = Vector.fromList fl, morph = []}
                end) exEntries
            val prev = case StringMap.find (#extraMap d, word) of SOME xs => xs | NONE => []
          in
            {
              limits = #limits d,
              aff = aff,
              baseTable = #baseTable d,
              baseWords = #baseWords d,
              extraMap = StringMap.insert (#extraMap d, word, newEntries @ prev),
              extraWords = word :: #extraWords d
            }
          end
    end

  (* ---- Case classification & case transforms ---- *)

  datatype word_case = CaseLower | CaseInitCap | CaseAllUpper | CaseMixed

  fun classifyCase (s : string) : word_case =
    let
      val n = String.size s
      fun scan (i, idx, hasUpper, hasLower, firstUpper, restUpper, restLower) =
        if i >= n then
          if not hasUpper then CaseLower
          else if not hasLower andalso firstUpper andalso (idx <= 1 orelse restUpper) then CaseAllUpper
          else if firstUpper andalso not restUpper then CaseInitCap
          else CaseMixed
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val cat = CodePoint.category cp
            val isUp = cat = CodePoint.UppercaseLetter orelse cat = CodePoint.TitlecaseLetter
            val isLo = cat = CodePoint.LowercaseLetter
            val fUp = if idx = 0 then isUp else firstUpper
            val rUp = if idx > 0 andalso isUp then true else restUpper
            val rLo = if idx > 0 andalso isLo then true else restLower
          in
            scan (i + w, idx + 1, hasUpper orelse isUp, hasLower orelse isLo, fUp, rUp, rLo)
          end
    in
      scan (0, 0, false, false, false, false, false)
    end

  fun toLowerFirst (s : string) : string =
    if s = "" then s
    else
      let
        val (cp, w) = Utf8.next (s, 0)
        val lo = CaseFold.toLowerString (Utf8.encode cp)
      in
        lo ^ String.extract (s, w, NONE)
      end

  fun toInitCap (s : string) : string =
    if s = "" then s
    else
      let
        val (cp, w) = Utf8.next (s, 0)
        val hi = CaseFold.toUpperString (Utf8.encode cp)
        val rest = CaseFold.toLowerString (String.extract (s, w, NONE))
      in
        hi ^ rest
      end

  (* ---- Core affix & dictionary derivation engine ---- *)

  fun stripSfx (w : string, rule : affix_rule, fullstrip : bool) : string option =
    let
      val app = #append rule
      val appLen = String.size app
      val wLen = String.size w
    in
      if (if fullstrip then wLen < appLen else wLen <= appLen) then NONE
      else if appLen > 0 andalso not (String.isSuffix app w) then NONE
      else
        let
          val cand = String.substring (w, 0, wLen - appLen) ^ #strip rule
        in
          if matchSfxCond (#cond rule, cand) then SOME cand else NONE
        end
    end

  fun stripPfx (w : string, rule : affix_rule, fullstrip : bool) : string option =
    let
      val app = #append rule
      val appLen = String.size app
      val wLen = String.size w
    in
      if (if fullstrip then wLen < appLen else wLen <= appLen) then NONE
      else if appLen > 0 andalso not (String.isPrefix app w) then NONE
      else
        let
          val cand = #strip rule ^ String.extract (w, appLen, NONE)
        in
          if matchPfxCond (#cond rule, cand) then SOME cand else NONE
        end
    end

  fun matchingSuffixes (aff : aff_config, w : string) : (affix_rule * string) list =
    let
      val wLen = String.size w
      val maxLen = Int.min (#maxSfxAppendLen aff, if #fullstrip aff then wLen else wLen - 1)
      fun collect (len, acc) =
        if len > maxLen then acc
        else
          let
            val suf = String.extract (w, wLen - len, NONE)
            val rules = case StringTable.find (#sfxByAppend aff, suf) of SOME rs => rs | NONE => []
            val acc' =
              List.foldl (fn (r, a) =>
                case stripSfx (w, r, #fullstrip aff) of
                  SOME stem => (r, stem) :: a
                | NONE => a) acc rules
          in
            collect (len + 1, acc')
          end
    in
      if wLen = 0 orelse (not (#fullstrip aff) andalso wLen = 0) then []
      else collect (0, [])
    end

  fun matchingPrefixes (aff : aff_config, w : string) : (affix_rule * string) list =
    let
      val wLen = String.size w
      val maxLen = Int.min (#maxPfxAppendLen aff, if #fullstrip aff then wLen else wLen - 1)
      fun collect (len, acc) =
        if len > maxLen then acc
        else
          let
            val pref = String.substring (w, 0, len)
            val rules = case StringTable.find (#pfxByAppend aff, pref) of SOME rs => rs | NONE => []
            val acc' =
              List.foldl (fn (r, a) =>
                case stripPfx (w, r, #fullstrip aff) of
                  SOME stem => (r, stem) :: a
                | NONE => a) acc rules
          in
            collect (len + 1, acc')
          end
    in
      if wLen = 0 then []
      else collect (0, [])
    end

  type raw_match = {
    entry : dic_entry,
    pfxs : affix_rule list,
    sfxs : affix_rule list
  }

  fun flagNameOf (aff : aff_config, fid : int) : string =
    if fid >= 0 andalso fid < Vector.length (#flagNames aff) then
      Vector.sub (#flagNames aff, fid)
    else Int.toString fid

  fun entryAllowed (
    aff : aff_config,
    entry : dic_entry,
    pfxs : affix_rule list,
    sfxs : affix_rule list,
    inCompound : bool,
    rejectKeepCase : bool
  ) : bool =
    let
      val eFlags = #flags entry
      fun anyRuleFlag opt =
        List.exists (fn r => hasOptFlag (#contFlags r, opt)) pfxs
        orelse List.exists (fn r => hasOptFlag (#contFlags r, opt)) sfxs
      val forbidden =
        hasOptFlag (eFlags, #forbiddenFlag aff) orelse anyRuleFlag (#forbiddenFlag aff)
      val keepCaseFail =
        rejectKeepCase andalso (hasOptFlag (eFlags, #keepCaseFlag aff) orelse anyRuleFlag (#keepCaseFlag aff))
      val onlyComp =
        (not inCompound)
        andalso (hasOptFlag (eFlags, #onlyInCompoundFlag aff) orelse anyRuleFlag (#onlyInCompoundFlag aff))
      val pfxCircum = List.exists (fn r => hasOptFlag (#contFlags r, #circumfixFlag aff)) pfxs
      val sfxCircum = List.exists (fn r => hasOptFlag (#contFlags r, #circumfixFlag aff)) sfxs
      val circumOk = (pfxCircum = sfxCircum)
      val needAffixOk =
        if null pfxs andalso null sfxs then
          not (hasOptFlag (eFlags, #needAffixFlag aff))
        else
          let
            val pNeed =
              case pfxs of
                [] => false
              | p :: _ =>
                  hasOptFlag (#contFlags p, #needAffixFlag aff)
                  andalso not (hasOptFlag (#contFlags p, #circumfixFlag aff) andalso sfxCircum)
            val sNeed =
              case sfxs of
                [] => false
              | s :: _ =>
                  hasOptFlag (#contFlags s, #needAffixFlag aff)
                  andalso not (hasOptFlag (#contFlags s, #circumfixFlag aff) andalso pfxCircum)
          in
            if null pfxs then not sNeed
            else if null sfxs then not pNeed
            else not (pNeed andalso sNeed)
          end
      val compoundPermitOk =
        if not inCompound then true
        else
          not (hasOptFlag (eFlags, #compoundForbidFlag aff))
          andalso not (anyRuleFlag (#compoundForbidFlag aff))
    in
      (not forbidden) andalso (not keepCaseFail) andalso (not onlyComp)
      andalso circumOk andalso needAffixOk andalso compoundPermitOk
    end

  fun isExplicitForbidden (d : dict, w : string) : bool =
    let
      val aff = #aff d
    in
      case #forbiddenFlag aff of
        NONE => false
      | SOME f =>
          List.exists (fn e => hasFlag (#flags e, f)) (lookupEntries (d, w))
    end

  fun matchExactCase (
    d : dict,
    w : string,
    inCompound : bool,
    rejectKeepCase : bool
  ) : raw_match list =
    if isExplicitForbidden (d, w) then []
    else
    let
      val aff = #aff d
      val matches = ref ([] : raw_match list)
      fun emit (e, ps, ss) =
        if entryAllowed (aff, e, ps, ss, inCompound, rejectKeepCase) then
          matches := {entry = e, pfxs = ps, sfxs = ss} :: !matches
        else ()

      (* 0. Direct dictionary hit *)
      val () = List.app (fn e => emit (e, [], [])) (lookupEntries (d, w))

      val sfxs1 = matchingSuffixes (aff, w)
      val pfxs1 = matchingPrefixes (aff, w)

      (* 1. Single suffix & 2-level suffix & prefix->suffix continuation (p1 applied before s1) *)
      val () = List.app (fn (s1, stem1) =>
        (List.app (fn e =>
           if hasFlag (#flags e, #flag s1) then emit (e, [], [s1]) else ())
           (lookupEntries (d, stem1));
         (* Double suffix: s1 outer, s2 inner on stem1 *)
         List.app (fn (s2, stem2) =>
           if hasFlag (#contFlags s2, #flag s1) then
             List.app (fn e =>
               if hasFlag (#flags e, #flag s2) then emit (e, [], [s1, s2]) else ())
               (lookupEntries (d, stem2))
           else ()) (matchingSuffixes (aff, stem1));
         (* Prefix p1 with continuation flag s1 (requires cross-product on both) *)
         if #crossProduct s1 then
           List.app (fn (p1, stem2) =>
             if #crossProduct p1 andalso hasFlag (#contFlags p1, #flag s1) then
               List.app (fn e =>
                 if hasFlag (#flags e, #flag p1) then emit (e, [p1], [s1]) else ())
                 (lookupEntries (d, stem2))
             else ()) (matchingPrefixes (aff, stem1))
         else ())) sfxs1

      (* 2. Single prefix & 2-level prefix & suffix->prefix continuation (s1 applied before p1) *)
      val () = List.app (fn (p1, stem1) =>
        (List.app (fn e =>
           if hasFlag (#flags e, #flag p1) then emit (e, [p1], []) else ())
           (lookupEntries (d, stem1));
         (* Double prefix: p1 outer, p2 inner on stem1 *)
         List.app (fn (p2, stem2) =>
           if hasFlag (#contFlags p2, #flag p1) then
             List.app (fn e =>
               if hasFlag (#flags e, #flag p2) then emit (e, [p1, p2], []) else ())
               (lookupEntries (d, stem2))
           else ()) (matchingPrefixes (aff, stem1));
         (* Suffix s1 with continuation flag p1 (requires cross-product on both) *)
         if #crossProduct p1 then
           List.app (fn (s1, stem2) =>
             if #crossProduct s1 andalso hasFlag (#contFlags s1, #flag p1) then
               List.app (fn e =>
                 if hasFlag (#flags e, #flag s1) then emit (e, [p1], [s1]) else ())
                 (lookupEntries (d, stem2))
             else ()) (matchingSuffixes (aff, stem1))
         else ())) pfxs1

      (* 3. Cross-product: prefix p1 + suffix s1 (and optional inner s2 / inner p2) *)
      val () = List.app (fn (p1, stemAfterPfx) =>
        if not (#crossProduct p1) then ()
        else
          let
            val sfxsFromMid = matchingSuffixes (aff, stemAfterPfx)
          in
            List.app (fn (s1, root) =>
              if not (#crossProduct s1) then ()
              else
                (List.app (fn e =>
                   if hasFlag (#flags e, #flag p1) andalso hasFlag (#flags e, #flag s1) then
                     emit (e, [p1], [s1])
                   else ()) (lookupEntries (d, root));
                 (* p1 + s1(outer) + s2(inner) *)
                 List.app (fn (s2, root2) =>
                   if hasFlag (#contFlags s2, #flag s1) then
                     List.app (fn e =>
                       if hasFlag (#flags e, #flag p1) andalso hasFlag (#flags e, #flag s2) then
                         emit (e, [p1], [s1, s2])
                       else ()) (lookupEntries (d, root2))
                   else ()) (matchingSuffixes (aff, root))))
              sfxsFromMid;
            (* p1(outer) + p2(inner) + s1 *)
            List.app (fn (p2, stemAfterPfx2) =>
              if hasFlag (#contFlags p2, #flag p1) andalso #crossProduct p2 then
                List.app (fn (s1, root) =>
                  if #crossProduct s1 then
                    List.app (fn e =>
                      if hasFlag (#flags e, #flag p2) andalso hasFlag (#flags e, #flag s1) then
                        emit (e, [p1, p2], [s1])
                      else ()) (lookupEntries (d, root))
                  else ()) (matchingSuffixes (aff, stemAfterPfx2))
              else ()) (matchingPrefixes (aff, stemAfterPfx))
          end) pfxs1
    in
      List.rev (!matches)
    end

  fun isForbiddenWithCase (d : dict, w : string) : bool =
    if isExplicitForbidden (d, w) then true
    else
      case classifyCase w of
        CaseLower => false
      | CaseMixed => false
      | CaseInitCap => isExplicitForbidden (d, toLowerFirst w)
      | CaseAllUpper =>
          isExplicitForbidden (d, CaseFold.toLowerString w)
          orelse isExplicitForbidden (d, toInitCap w)

  fun matchWordWithCase (d : dict, w : string, inCompound : bool) : raw_match list =
    if w = "" then []
    else
      let
        val exact = matchExactCase (d, w, inCompound, false)
      in
        if not (null exact) then exact
        else if isExplicitForbidden (d, w) then []
        else
          case classifyCase w of
            CaseLower => []
          | CaseMixed => []
          | CaseInitCap =>
              matchExactCase (d, toLowerFirst w, inCompound, true)
          | CaseAllUpper =>
              let
                val lo = CaseFold.toLowerString w
                val m1 = matchExactCase (d, lo, inCompound, true)
              in
                if not (null m1) then m1
                else matchExactCase (d, toInitCap w, inCompound, true)
              end
      end

  fun checkSingleWord (d : dict, w : string, inCompound : bool) : bool =
    not (null (matchWordWithCase (d, w, inCompound)))

  (* ---- Compound word checking ---- *)

  fun hasAnyCompoundFlag (aff : aff_config) : bool =
    isSome (#compoundFlag aff)
    orelse isSome (#compoundBeginFlag aff)
    orelse isSome (#compoundMiddleFlag aff)
    orelse isSome (#compoundEndFlag aff)

  fun compoundPartFlagsOk (aff : aff_config, rm : raw_match, pos : int, isLast : bool) : bool =
    let
      val fl = #flags (#entry rm)
      val required =
        if pos = 0 then
          hasOptFlag (fl, #compoundFlag aff) orelse hasOptFlag (fl, #compoundBeginFlag aff)
        else if isLast then
          hasOptFlag (fl, #compoundFlag aff) orelse hasOptFlag (fl, #compoundEndFlag aff)
        else
          hasOptFlag (fl, #compoundFlag aff) orelse hasOptFlag (fl, #compoundMiddleFlag aff)
      val permitOk =
        let
          fun innerAffixOk [] = true
            | innerAffixOk rs =
                case #compoundPermitFlag aff of
                  NONE => false
                | SOME pf =>
                    List.all (fn r =>
                      hasFlag (#contFlags r, pf)
                      andalso not (hasOptFlag (#contFlags r, #compoundForbidFlag aff))) rs
          fun outerAffixOk rs =
            List.all (fn r => not (hasOptFlag (#contFlags r, #compoundForbidFlag aff))) rs
        in
          if pos = 0 andalso not isLast then
            outerAffixOk (#pfxs rm) andalso innerAffixOk (#sfxs rm)
          else if pos > 0 andalso isLast then
            innerAffixOk (#pfxs rm) andalso outerAffixOk (#sfxs rm)
          else if pos > 0 andalso not isLast then
            innerAffixOk (#pfxs rm) andalso innerAffixOk (#sfxs rm)
          else
            outerAffixOk (#pfxs rm) andalso outerAffixOk (#sfxs rm)
        end
    in
      required andalso permitOk
    end

  fun checkBoundaryConditions (
    d : dict,
    aff : aff_config,
    left : string,
    right : string
  ) : bool =
    let
      val dupOk = (not (#checkCompoundDup aff)) orelse (left <> right)
      val caseOk =
        if not (#checkCompoundCase aff) then true
        else
          let
            val lVec = toScalarVec left
            val rVec = toScalarVec right
            val lLast = Vector.sub (lVec, Vector.length lVec - 1)
            val rFirst = Vector.sub (rVec, 0)
            val lCat = CodePoint.category lLast
            val rCat = CodePoint.category rFirst
          in
            not (lCat = CodePoint.LowercaseLetter
                 andalso (rCat = CodePoint.UppercaseLetter orelse rCat = CodePoint.TitlecaseLetter))
          end
      val tripleOk =
        if not (#checkCompoundTriple aff) then true
        else
          let
            val lVec = toScalarVec left
            val rVec = toScalarVec right
            val ln = Vector.length lVec
            val rn = Vector.length rVec
            val triple1 =
              ln >= 2 andalso rn >= 1
              andalso Vector.sub (lVec, ln - 1) = Vector.sub (lVec, ln - 2)
              andalso Vector.sub (lVec, ln - 1) = Vector.sub (rVec, 0)
            val triple2 =
              ln >= 1 andalso rn >= 2
              andalso Vector.sub (lVec, ln - 1) = Vector.sub (rVec, 0)
              andalso Vector.sub (rVec, 0) = Vector.sub (rVec, 1)
          in
            not (triple1 orelse triple2)
          end
      val repOk =
        if not (#checkCompoundRep aff) then true
        else
          let
            val combined = left ^ right
          in
            not (List.exists (fn rr =>
              if #anchorStart rr orelse #anchorEnd rr then false
              else
                let val pat = #pattern rr
                in
                  String.isSubstring pat combined andalso
                  (* Check if replacing boundary occurrence yields a valid non-compound word *)
                  let
                    val plen = String.size pat
                    val clen = String.size combined
                    val lLen = String.size left
                    fun scan i =
                      if i + plen > clen then false
                      else if i < lLen andalso i + plen > lLen
                              andalso String.substring (combined, i, plen) = pat
                      then
                        let
                          val cand =
                            String.substring (combined, 0, i)
                            ^ #replacement rr
                            ^ String.extract (combined, i + plen, NONE)
                        in
                          checkSingleWord (d, cand, false) orelse scan (i + 1)
                        end
                      else scan (i + 1)
                  in
                    scan 0
                  end
                end) (#reps aff))
          end
    in
      dupOk andalso caseOk andalso tripleOk andalso repOk
    end

  fun checkFlagCompound (d : dict, w : string) : string list option =
    let
      val aff = #aff d
      val minChars = Int.max (1, #compoundMin aff)
      val maxDepth = Int.min (#compoundWordMax aff, #maxCompoundDepth (#limits d))
      val maxBytes = Int.max (128, maxDepth * 32)
    in
      if not (hasAnyCompoundFlag aff) orelse String.size w > maxBytes then NONE
      else
        let
          val sv = toScalarVec w
          val nScalars = Vector.length sv
          val byteOffs =
            let
              val arr = Array.array (nScalars + 1, 0)
              fun fill (k, b) =
                if k >= nScalars then Array.update (arr, nScalars, b)
                else
                  let val (_, wd) = Utf8.next (w, b)
                  in Array.update (arr, k, b); fill (k + 1, b + wd) end
            in
              fill (0, 0);
              Vector.tabulate (nScalars + 1, fn i => Array.sub (arr, i))
            end
          fun sliceScalars (lo, hi) =
            let
              val b0 = Vector.sub (byteOffs, lo)
              val b1 = Vector.sub (byteOffs, hi)
            in
              String.substring (w, b0, b1 - b0)
            end
          val steps = ref 0
          val maxSteps = 4096
          val hasBoundaryChecks =
            #checkCompoundDup aff
            orelse #checkCompoundCase aff
            orelse #checkCompoundTriple aff
            orelse #checkCompoundRep aff
          (* Memoize failed (startScalar, depth) states only when independent of prevOpt *)
          val failed = Array.array ((nScalars + 1) * (maxDepth + 1), false)
          fun canMemo dep = (not hasBoundaryChecks) orelse dep = 0
          fun isFailed (s, dep) =
            canMemo dep andalso Array.sub (failed, s * (maxDepth + 1) + dep)
          fun markFailed (s, dep) =
            if canMemo dep then Array.update (failed, s * (maxDepth + 1) + dep, true) else ()

          fun dfs (startIdx : int, depth : int, prevOpt : string option) : string list option =
            if !steps >= maxSteps orelse depth > maxDepth then NONE
            else if isFailed (startIdx, depth) then NONE
            else
              let
                val _ = steps := !steps + 1
                val rem = nScalars - startIdx
              in
                if rem < minChars then NONE
                else
                  let
                    (* Try full remaining suffix as final part if depth >= 1 *)
                    val directRes =
                      if depth >= 1 then
                        let
                          val part = sliceScalars (startIdx, nScalars)
                          val ms = matchWordWithCase (d, part, true)
                          val ok = List.exists (fn rm => compoundPartFlagsOk (aff, rm, depth, true)) ms
                          val bndOk =
                            case prevOpt of
                              NONE => true
                            | SOME prev => checkBoundaryConditions (d, aff, prev, part)
                        in
                          if ok andalso bndOk then SOME [part] else NONE
                        end
                      else NONE
                  in
                    case directRes of
                      SOME res => SOME res
                    | NONE =>
                        if depth + 1 >= maxDepth then (markFailed (startIdx, depth); NONE)
                        else
                          let
                            val maxEnd = nScalars - minChars
                            fun trySplit endIdx =
                              if endIdx > maxEnd orelse !steps >= maxSteps then
                                (markFailed (startIdx, depth); NONE)
                              else
                                let
                                  val part = sliceScalars (startIdx, endIdx)
                                  val ms = matchWordWithCase (d, part, true)
                                  val partOk = List.exists (fn rm => compoundPartFlagsOk (aff, rm, depth, false)) ms
                                  val bndOk =
                                    case prevOpt of
                                      NONE => true
                                    | SOME prev => checkBoundaryConditions (d, aff, prev, part)
                                in
                                  if partOk andalso bndOk then
                                    case dfs (endIdx, depth + 1, SOME part) of
                                      SOME rest => SOME (part :: rest)
                                    | NONE =>
                                        (* SIMPLIFIEDTRIPLE: if part ends with C and next starts with C, try inserting extra C *)
                                        if #simplifiedTriple aff andalso endIdx - startIdx >= 2
                                           andalso Vector.sub (sv, endIdx - 1) = Vector.sub (sv, endIdx - 2)
                                        then
                                          let
                                            val extraCh = Utf8.encode (Vector.sub (sv, endIdx - 1))
                                            val rightWithTriple =
                                              extraCh ^ sliceScalars (endIdx, nScalars)
                                            val msRight = matchWordWithCase (d, rightWithTriple, true)
                                            val rOk = List.exists (fn rm => compoundPartFlagsOk (aff, rm, depth + 1, true)) msRight
                                          in
                                            if rOk then SOME [part, rightWithTriple]
                                            else trySplit (endIdx + 1)
                                          end
                                        else trySplit (endIdx + 1)
                                  else trySplit (endIdx + 1)
                                end
                          in
                            trySplit (startIdx + minChars)
                          end
                  end
              end
        in
          if nScalars < 2 * minChars then NONE
          else dfs (0, 0, NONE)
        end
    end

  fun checkCompoundRule (d : dict, w : string) : string list option =
    let
      val aff = #aff d
      val rules = #compoundRules aff
      val minChars = Int.max (1, #compoundMin aff)
      val maxDepth = #maxCompoundDepth (#limits d)
      val maxScalars = 128
      val maxBytes = Int.min (512, Int.max (128, maxDepth * 32))
    in
      if null rules orelse String.size w > maxBytes then NONE
      else
        let
          val sv = toScalarVec w
          val nScalars = Vector.length sv
        in
          if nScalars < 2 * minChars orelse nScalars > maxScalars then NONE
          else
            let
              val byteOffs =
                let
                  val arr = Array.array (nScalars + 1, 0)
                  fun fill (k, b) =
                    if k >= nScalars then Array.update (arr, nScalars, b)
                    else
                      let val (_, wd) = Utf8.next (w, b)
                      in Array.update (arr, k, b); fill (k + 1, b + wd) end
                in
                  fill (0, 0);
                  Vector.tabulate (nScalars + 1, fn i => Array.sub (arr, i))
                end
              fun sliceScalars (lo, hi) =
                let
                  val b0 = Vector.sub (byteOffs, lo)
                  val b1 = Vector.sub (byteOffs, hi)
                in
                  String.substring (w, b0, b1 - b0)
                end
              (* Precompute matches for each (lo, hi) slice *)
              val segCache : raw_match list option Array.array =
                Array.array ((nScalars + 1) * (nScalars + 1), NONE)
              fun getSeg (lo, hi) =
                let val idx = lo * (nScalars + 1) + hi
                in
                  case Array.sub (segCache, idx) of
                    SOME ms => ms
                  | NONE =>
                      let
                        val sub = sliceScalars (lo, hi)
                        val ms = matchWordWithCase (d, sub, true)
                      in
                        Array.update (segCache, idx, SOME ms);
                        ms
                      end
                end
              fun innerAffixOk [] = true
                | innerAffixOk rs =
                    case #compoundPermitFlag aff of
                      NONE => false
                    | SOME pf =>
                        List.all (fn r =>
                          hasFlag (#contFlags r, pf)
                          andalso not (hasOptFlag (#contFlags r, #compoundForbidFlag aff))) rs
              fun segHasAnyFlag (lo, hi, fids : int vector, isFirst : bool, isLast : bool) : bool =
                let
                  val ms = getSeg (lo, hi)
                  val nf = Vector.length fids
                  fun checkFlag rm =
                    let
                      val affOk =
                        (isFirst orelse innerAffixOk (#pfxs rm))
                        andalso (isLast orelse innerAffixOk (#sfxs rm))
                      fun go k =
                        if k >= nf then false
                        else if hasFlag (#flags (#entry rm), Vector.sub (fids, k)) then true
                        else go (k + 1)
                    in
                      affOk andalso go 0
                    end
                in
                  List.exists checkFlag ms
                end

              val steps = ref 0
              val maxSteps = 4096

              fun runRule (atoms : compound_rule_atom list) : string list option =
                let
                  val atomVec = Vector.fromList atoms
                  val numAtoms = Vector.length atomVec
                  (* Store minimum failed depth at (pos, ai); maxDepth + 1 = unfailed *)
                  val memo = Array.array ((nScalars + 1) * (numAtoms + 1), maxDepth + 1)
                  fun matchAt (pos : int, ai : int, depth : int) : string list option =
                    if !steps >= maxSteps orelse depth > maxDepth then NONE
                    else if pos = nScalars andalso ai = numAtoms then SOME []
                    else if ai >= numAtoms then NONE
                    else
                      let
                        val mIdx = pos * (numAtoms + 1) + ai
                      in
                        if depth >= Array.sub (memo, mIdx) then NONE
                        else
                          let
                            val _ = steps := !steps + 1
                            val atom = Vector.sub (atomVec, ai)
                            val fids = #flags atom
                            fun tryConsume (nxtAi : int) : string list option =
                              let
                                fun loop endPos =
                                  if endPos > nScalars orelse !steps >= maxSteps then NONE
                                  else if segHasAnyFlag (pos, endPos, fids, pos = 0, endPos = nScalars) then
                                    case matchAt (endPos, nxtAi, depth + 1) of
                                      SOME rest => SOME (sliceScalars (pos, endPos) :: rest)
                                    | NONE => loop (endPos + 1)
                                  else loop (endPos + 1)
                              in
                                loop (pos + minChars)
                              end
                            val res =
                              case #quant atom of
                                QuantOne => tryConsume (ai + 1)
                              | QuantOpt =>
                                  (case tryConsume (ai + 1) of
                                     SOME r => SOME r
                                   | NONE => matchAt (pos, ai + 1, depth))
                              | QuantStar =>
                                  (case tryConsume ai of
                                     SOME r => SOME r
                                   | NONE => matchAt (pos, ai + 1, depth))
                          in
                            case res of
                              SOME _ => res
                            | NONE =>
                                (if !steps < maxSteps andalso depth < Array.sub (memo, mIdx) then
                                   Array.update (memo, mIdx, depth)
                                 else ();
                                 NONE)
                          end
                      end
                in
                  matchAt (0, 0, 0)
                end

              fun tryRules [] = NONE
                | tryRules (r :: rs) =
                    if !steps >= maxSteps then NONE
                    else
                      case runRule r of
                        SOME parts =>
                          if List.length parts >= 2 then SOME parts else tryRules rs
                      | NONE => tryRules rs
            in
              tryRules rules
            end
        end
    end

  fun checkDirectOrCompound (d : dict, w : string) : bool =
    if w = "" then true
    else if checkSingleWord (d, w, false) then true
    else if isForbiddenWithCase (d, w) then false
    else
      case checkCompoundRule (d, w) of
        SOME _ => true
      | NONE => isSome (checkFlagCompound (d, w))

  fun splitOnBreaks (d : dict, w : string) : string list option =
    let
      val aff = #aff d
      val br = #breaks aff
      val starts = #startBreaks br
      val ends = #endBreaks br
      val mids = #midBreaks br
      val maxParts = Int.min (10, #maxCompoundDepth (#limits d))
      val maxDepth = Int.max (16, maxParts * 2)
      val failed = StringTable.new 32
      val steps = ref 0
      val maxSteps = 512

      fun tryBreaks (cur : string, depth : int) : string list option =
        if cur = "" orelse depth > maxDepth orelse !steps >= maxSteps then NONE
        else if StringTable.member (failed, cur) then NONE
        else if checkDirectOrCompound (d, cur) then SOME [cur]
        else
          let
            val _ = steps := !steps + 1
            val len = String.size cur

            fun tryStart [] = NONE
              | tryStart (p :: ps) =
                  let val plen = String.size p
                  in
                    if plen > 0 andalso len > plen andalso String.isPrefix p cur then
                      case tryBreaks (String.extract (cur, plen, NONE), depth + 1) of
                        SOME parts => SOME parts
                      | NONE => tryStart ps
                    else tryStart ps
                  end

            fun tryEnd [] = NONE
              | tryEnd (p :: ps) =
                  let val plen = String.size p
                  in
                    if plen > 0 andalso len > plen andalso String.isSuffix p cur then
                      case tryBreaks (String.substring (cur, 0, len - plen), depth + 1) of
                        SOME parts => SOME parts
                      | NONE => tryEnd ps
                    else tryEnd ps
                  end

            fun tryMid [] = NONE
              | tryMid (m :: ms) =
                  let
                    val ml = String.size m
                    fun scan i =
                      if ml <= 0 orelse i + ml >= len orelse !steps >= maxSteps then NONE
                      else if String.substring (cur, i, ml) = m then
                        let
                          val left = String.substring (cur, 0, i)
                          val right = String.extract (cur, i + ml, NONE)
                        in
                          case tryBreaks (left, depth + 1) of
                            NONE => scan (i + 1)
                          | SOME lParts =>
                              case tryBreaks (right, depth + 1) of
                                NONE => scan (i + 1)
                              | SOME rParts =>
                                  let val combined = lParts @ rParts
                                  in
                                    if List.length combined <= maxParts then SOME combined
                                    else scan (i + 1)
                                  end
                        end
                      else scan (i + 1)
                  in
                    if ml <= 0 orelse len < ml + 2 then tryMid ms
                    else
                      case scan 1 of
                        SOME parts => SOME parts
                      | NONE => tryMid ms
                  end

            val res =
              case tryStart starts of
                SOME p => SOME p
              | NONE =>
                  case tryEnd ends of
                    SOME p => SOME p
                  | NONE => tryMid mids
          in
            case res of
              SOME parts =>
                if List.length parts <= maxParts then SOME parts else NONE
            | NONE =>
                (StringTable.insert (failed, cur, ());
                 NONE)
          end
    in
      if null starts andalso null ends andalso null mids then NONE
      else tryBreaks (w, 0)
    end

  fun checkNormalized (d : dict, w : string) : bool =
    if w = "" then true
    else if checkDirectOrCompound (d, w) then true
    else isSome (splitOnBreaks (d, w))

  fun normalizeInput (d : dict, rawWord : string) : string =
    stripIgnored (#ignoreChars (#aff d), applyConv (#iconv (#aff d), rawWord))

  fun check (d : dict) (rawWord : string) : bool =
    checkNormalized (d, normalizeInput (d, rawWord))

  (* ---- analyze & stem ---- *)

  fun rawMatchToAnalysis (aff : aff_config, rm : raw_match) : morph_analysis =
    let
      val e = #entry rm
      val stFromMorph =
        List.find (fn (k, _) => k = "st") (#morph e)
      val stemStr =
        case stFromMorph of
          SOME (_, v) => v
        | NONE => #word e
      val pfxStrs = List.map (fn r =>
        if #append r <> "" then #append r else #flagName r) (#pfxs rm)
      val sfxStrs = List.map (fn r =>
        if #append r <> "" then #append r else #flagName r) (#sfxs rm)
      val flFields =
        List.map (fn r => ("fl", #flagName r)) (#pfxs rm)
        @ List.map (fn r => ("fl", #flagName r)) (#sfxs rm)
      val pfxMorph = List.concat (List.map #morph (#pfxs rm))
      val sfxMorph = List.concat (List.map #morph (#sfxs rm))
      val baseMorph =
        if isSome stFromMorph then #morph e
        else ("st", #word e) :: #morph e
    in
      {
        stem = stemStr,
        prefixes = pfxStrs,
        suffixes = sfxStrs,
        fields = baseMorph @ pfxMorph @ sfxMorph @ flFields
      }
    end

  fun analyze (d : dict) (rawWord : string) : morph_analysis list =
    let
      val w = normalizeInput (d, rawWord)
    in
      if w = "" then []
      else
        let
          val single = matchWordWithCase (d, w, false)
        in
          if not (null single) then
            List.map (fn rm => rawMatchToAnalysis (#aff d, rm)) single
          else
            case checkCompoundRule (d, w) of
              SOME parts =>
                [{
                  stem = w,
                  prefixes = [],
                  suffixes = [],
                  fields = List.map (fn p => ("pa", p)) parts
                }]
            | NONE =>
                case checkFlagCompound (d, w) of
                  SOME parts =>
                    [{
                      stem = w,
                      prefixes = [],
                      suffixes = [],
                      fields = List.map (fn p => ("pa", p)) parts
                    }]
                | NONE =>
                    case splitOnBreaks (d, w) of
                      SOME parts =>
                        [{
                          stem = w,
                          prefixes = [],
                          suffixes = [],
                          fields = List.map (fn p => ("pa", p)) parts
                        }]
                    | NONE => []
        end
    end

  fun stem (d : dict) (rawWord : string) : string list =
    dedupStringsPreserve (List.map #stem (analyze d rawWord))

  (* ---- generate ---- *)

  fun applyRuleForwardSfx (w : string, r : affix_rule, fullstrip : bool) : string option =
    let
      val strip = #strip r
      val slen = String.size strip
      val wlen = String.size w
    in
      if (if fullstrip then wlen < slen else wlen <= slen) then NONE
      else if slen > 0 andalso not (String.isSuffix strip w) then NONE
      else if not (matchSfxCond (#cond r, w)) then NONE
      else SOME (String.substring (w, 0, wlen - slen) ^ #append r)
    end

  fun applyRuleForwardPfx (w : string, r : affix_rule, fullstrip : bool) : string option =
    let
      val strip = #strip r
      val slen = String.size strip
      val wlen = String.size w
    in
      if (if fullstrip then wlen < slen else wlen <= slen) then NONE
      else if slen > 0 andalso not (String.isPrefix strip w) then NONE
      else if not (matchPfxCond (#cond r, w)) then NONE
      else SOME (#append r ^ String.extract (w, slen, NONE))
    end

  fun generate (d : dict) (rawWord : string, rawExample : string) : string list =
    let
      val aff = #aff d
      val wNorm = normalizeInput (d, rawWord)
      val exNorm = normalizeInput (d, rawExample)
      val exMatches = matchWordWithCase (d, exNorm, false)
      val wordMatches = matchWordWithCase (d, wNorm, false)
      val wordStems =
        if null wordMatches then [wNorm]
        else dedupStringsPreserve (List.map (fn rm => #word (#entry rm)) wordMatches)
      val results = ref ([] : string list)
      fun emit s =
        if checkNormalized (d, s) then
          results := applyConv (#oconv aff, s) :: !results
        else ()
      fun tryGenerateFromEx (baseWord : string, exRm : raw_match) : unit =
        let
          val baseEntries = lookupEntries (d, baseWord)
        in
          List.app (fn e =>
            let
              fun applyPfxs (cur : string, []) = [cur]
                | applyPfxs (cur, p :: ps) =
                    let
                      val candidates =
                        case IntMap.find (#pfxByFlag aff, #flag p) of
                          SOME rs =>
                            (* Prefer the exact matching rule first, then sibling rules of the same flag *)
                            p :: List.filter (fn r => #strip r <> #strip p orelse #append r <> #append p) rs
                        | NONE => [p]
                      fun tryOne (r, acc) =
                        case applyRuleForwardPfx (cur, r, #fullstrip aff) of
                          SOME nxt => applyPfxs (nxt, ps) @ acc
                        | NONE => acc
                    in
                      List.foldr tryOne [] candidates
                    end
              fun applySfxs (cur : string, []) = [cur]
                | applySfxs (cur, s :: ss) =
                    let
                      val candidates =
                        case IntMap.find (#sfxByFlag aff, #flag s) of
                          SOME rs =>
                            s :: List.filter (fn r => #strip r <> #strip s orelse #append r <> #append s) rs
                        | NONE => [s]
                      fun tryOne (r, acc) =
                        case applyRuleForwardSfx (cur, r, #fullstrip aff) of
                          SOME nxt => applySfxs (nxt, ss) @ acc
                        | NONE => acc
                    in
                      List.foldr tryOne [] candidates
                    end
              (* Apply inner affixes first, then outer *)
              val pfxOrder = List.rev (#pfxs exRm)
              val sfxOrder = List.rev (#sfxs exRm)
              val hasReqPfx =
                case pfxOrder of
                  [] => true
                | p0 :: _ => hasFlag (#flags e, #flag p0)
              val hasReqSfx =
                case sfxOrder of
                  [] => true
                | s0 :: _ => hasFlag (#flags e, #flag s0)
            in
              if hasReqPfx andalso hasReqSfx then
                let
                  val afterSfxs = applySfxs (baseWord, sfxOrder)
                  val finals = List.concat (List.map (fn mid => applyPfxs (mid, pfxOrder)) afterSfxs)
                in
                  List.app emit finals
                end
              else ()
            end) baseEntries
        end
    in
      List.app (fn exRm =>
        List.app (fn bw => tryGenerateFromEx (bw, exRm)) wordStems) exMatches;
      (* Also check matching morphological is:/ts:/ds: tags if any *)
      let
        val exAnalyses = analyze d rawExample
        val targetTags =
          List.concat (List.map (fn a =>
            List.filter (fn (k, _) => k = "is" orelse k = "ts" orelse k = "ds" orelse k = "po") (#fields a))
            exAnalyses)
      in
        if null targetTags then ()
        else
          List.app (fn bw =>
            List.app (fn e =>
              let
                fun tryRulesOnFlag fid =
                  let
                    val sRules = case IntMap.find (#sfxByFlag aff, fid) of SOME rs => rs | NONE => []
                    val pRules = case IntMap.find (#pfxByFlag aff, fid) of SOME rs => rs | NONE => []
                  in
                    List.app (fn r =>
                      if List.exists (fn (k, v) =>
                           List.exists (fn (tk, tv) => k = tk andalso v = tv) targetTags) (#morph r)
                      then
                        case applyRuleForwardSfx (bw, r, #fullstrip aff) of
                          SOME cand => emit cand
                        | NONE => ()
                      else ()) sRules;
                    List.app (fn r =>
                      if List.exists (fn (k, v) =>
                           List.exists (fn (tk, tv) => k = tk andalso v = tv) targetTags) (#morph r)
                      then
                        case applyRuleForwardPfx (bw, r, #fullstrip aff) of
                          SOME cand => emit cand
                        | NONE => ()
                      else ()) pRules
                  end
              in
                Vector.app tryRulesOnFlag (#flags e)
              end) (lookupEntries (d, bw))) wordStems
      end;
      dedupStringsPreserve (List.rev (!results))
    end

  (* ---- Suggestions ---- *)

  fun isSuggestibleMatch (aff : aff_config, rm : raw_match) : bool =
    let
      val eFlags = #flags (#entry rm)
      fun anyRule opt =
        List.exists (fn r => hasOptFlag (#contFlags r, opt)) (#pfxs rm)
        orelse List.exists (fn r => hasOptFlag (#contFlags r, opt)) (#sfxs rm)
    in
      not (hasOptFlag (eFlags, #noSuggestFlag aff)
           orelse hasOptFlag (eFlags, #substandardFlag aff)
           orelse anyRule (#noSuggestFlag aff)
           orelse anyRule (#substandardFlag aff))
    end

  fun checkSuggestible (d : dict, w : string) : bool =
    if w = "" then false
    else
      let
        val aff = #aff d
        val ms = matchWordWithCase (d, w, false)
      in
        if not (null ms) then List.exists (fn rm => isSuggestibleMatch (aff, rm)) ms
        else if isForbiddenWithCase (d, w) then false
        else
          isSome (checkCompoundRule (d, w))
          orelse isSome (checkFlagCompound (d, w))
      end

  fun checkSuggestiblePhrase (d : dict, cand : string) : bool =
    if checkSuggestible (d, cand) then true
    else if CharVector.exists (fn c => c = #" ") cand then
      let
        val parts = String.tokens (fn c => c = #" ") cand
      in
        case parts of
          _ :: _ :: _ => List.all (fn p => checkSuggestible (d, p)) parts
        | _ => false
      end
    else false

  fun phoneEncode (rules : phone_rule list, s : string) : string =
    if null rules then NlpSimilarity.metaphone s
    else
      let
        val upper = CaseFold.toUpperString s
        val n = String.size upper
        val buf = CharBuf.new n
        fun tryRule (i, []) = NONE
          | tryRule (i, (pr : phone_rule) :: rs) =
              let
                val pat = #pattern pr
                val plen = String.size pat
              in
                if plen > 0 andalso i + plen <= n andalso String.substring (upper, i, plen) = pat then
                  SOME (#replacement pr, plen)
                else tryRule (i, rs)
              end
        fun go i =
          if i >= n then CharBuf.toString buf
          else
            case tryRule (i, rules) of
              SOME (rep, plen) => (CharBuf.pushString (buf, rep); go (i + plen))
            | NONE => go (i + 1)
      in
        go 0
      end

  fun suggest (d : dict) {maxSuggestions : int} (rawWord : string) : string list =
    let
      val aff = #aff d
      val cap = Int.min (Int.max (0, maxSuggestions), #maxSuggestions (#limits d))
      val w = normalizeInput (d, rawWord)
    in
      if cap = 0 orelse w = "" then []
      else
        let
          val seen = StringTable.new 64
          val outRev : string list ref = ref []
          val countRef = ref 0
          val checksRef = ref 0
          val maxChecks = 4096
          val maxPermLen = 64

          fun full () = !countRef >= cap
          fun canWork () = not (full ()) andalso !checksRef < maxChecks

          fun addSug (cand : string) : unit =
            if not (canWork ()) then ()
            else
              let
                val _ = checksRef := !checksRef + 1
                val oconvCand = applyConv (#oconv aff, cand)
              in
                if StringTable.member (seen, oconvCand) then ()
                else if checkSuggestiblePhrase (d, cand) then
                  (StringTable.insert (seen, oconvCand, ());
                   outRev := oconvCand :: !outRev;
                   countRef := !countRef + 1)
                else ()
              end

          val wBytes = String.size w
          val (chars, byteOffs) =
            let
              fun scan (b, chAcc, offAcc) =
                if b >= wBytes then
                  (Vector.fromList (List.rev chAcc),
                   Vector.fromList (List.rev (wBytes :: offAcc)))
                else
                  let val (_, wd) = Utf8.next (w, b)
                  in scan (b + wd, String.substring (w, b, wd) :: chAcc, b :: offAcc) end
            in
              scan (0, [], [])
            end
          val nChars = Vector.length chars
          fun sliceRange (lo, hi) =
            let
              val b0 = Vector.sub (byteOffs, lo)
              val b1 = Vector.sub (byteOffs, hi)
            in
              String.substring (w, b0, b1 - b0)
            end
          fun sliceBefore i = String.substring (w, 0, Vector.sub (byteOffs, i))
          fun sliceFrom i = String.extract (w, Vector.sub (byteOffs, i), NONE)

          (* Stage 1: Case variants (InitCap, AllUpper, AllLower) *)
          val () =
            if nChars <= 256 then
              (addSug (toInitCap w);
               addSug (CaseFold.toUpperString w);
               addSug (CaseFold.toLowerString w))
            else ()

          (* Stage 2: REP substitutions *)
          val () =
            if not (canWork ()) orelse nChars > 256 then ()
            else
              List.app (fn (rr : rep_rule) =>
                if not (canWork ()) then ()
                else
                  let
                    val pat = #pattern rr
                    val plen = String.size pat
                  in
                    if plen = 0 orelse plen > wBytes then ()
                    else if #anchorStart rr andalso #anchorEnd rr then
                      if w = pat then addSug (#replacement rr) else ()
                    else if nChars > maxPermLen then ()
                    else if #anchorStart rr then
                      if String.isPrefix pat w then
                        addSug (#replacement rr ^ String.extract (w, plen, NONE))
                      else ()
                    else if #anchorEnd rr then
                      if String.isSuffix pat w then
                        addSug (String.substring (w, 0, wBytes - plen) ^ #replacement rr)
                      else ()
                    else
                      let
                        fun scan i =
                          if i + plen > wBytes orelse not (canWork ()) then ()
                          else
                            (if String.substring (w, i, plen) = pat then
                               addSug (String.substring (w, 0, i)
                                       ^ #replacement rr
                                       ^ String.extract (w, i + plen, NONE))
                             else ();
                             scan (i + 1))
                      in
                        scan 0
                      end
                  end) (#reps aff)

          (* Stage 3: MAP character-class permutations *)
          val () =
            if not (canWork ()) orelse null (#maps aff) orelse nChars > maxPermLen then ()
            else
              let
                fun mapMatches ch =
                  List.filter (fn grp => List.exists (fn g => g = ch) grp) (#maps aff)
                fun tryPos i =
                  if i >= nChars orelse not (canWork ()) then ()
                  else
                    let
                      val ch = Vector.sub (chars, i)
                      val grps = mapMatches ch
                      val left = sliceBefore i
                      val right = sliceFrom (i + 1)
                    in
                      List.app (fn grp =>
                        List.app (fn alt =>
                          if alt <> ch andalso canWork () then
                            addSug (left ^ alt ^ right)
                          else ()) grp) grps;
                      tryPos (i + 1)
                    end
              in
                tryPos 0
              end

          (* Stage 4: Adjacent swaps (transpose) & single deletions *)
          val () =
            if not (canWork ()) orelse nChars < 2 orelse nChars > maxPermLen then ()
            else
              let
                fun swaps i =
                  if i + 1 >= nChars orelse not (canWork ()) then ()
                  else
                    let
                      val cand =
                        sliceBefore i
                        ^ Vector.sub (chars, i + 1)
                        ^ Vector.sub (chars, i)
                        ^ sliceFrom (i + 2)
                    in
                      addSug cand;
                      swaps (i + 1)
                    end
                fun omits i =
                  if i >= nChars orelse not (canWork ()) then ()
                  else
                    (addSug (sliceBefore i ^ sliceFrom (i + 1));
                     omits (i + 1))
              in
                swaps 0;
                omits 0
              end

          (* Stage 5: KEY keyboard adjacency substitutions *)
          val () =
            if not (canWork ()) orelse null (#keyGroups aff) orelse nChars > maxPermLen then ()
            else
              let
                fun neighborsOf (ch : string) : string list =
                  let
                    fun scanGroup (grp : string, acc : string list) =
                      let
                        val gs = Vector.fromList (scalarSlices grp)
                        val m = Vector.length gs
                        fun collect (k, a) =
                          if k >= m then a
                          else if Vector.sub (gs, k) = ch then
                            let
                              val a1 = if k > 0 then Vector.sub (gs, k - 1) :: a else a
                              val a2 = if k + 1 < m then Vector.sub (gs, k + 1) :: a1 else a1
                            in
                              collect (k + 1, a2)
                            end
                          else collect (k + 1, a)
                      in
                        collect (0, acc)
                      end
                  in
                    List.foldl scanGroup [] (#keyGroups aff)
                  end
                fun tryKey i =
                  if i >= nChars orelse not (canWork ()) then ()
                  else
                    let
                      val ch = Vector.sub (chars, i)
                      val alts = neighborsOf ch
                      val left = sliceBefore i
                      val right = sliceFrom (i + 1)
                    in
                      List.app (fn a => if canWork () then addSug (left ^ a ^ right) else ()) alts;
                      tryKey (i + 1)
                    end
              in
                tryKey 0
              end

          (* Stage 6: Word splits ("alot" -> "a lot") *)
          val () =
            if not (canWork ()) orelse #noSplitSugs aff orelse nChars < 2 orelse nChars > maxPermLen then ()
            else
              let
                fun trySplit i =
                  if i >= nChars orelse not (canWork ()) then ()
                  else
                    let
                      val _ = checksRef := !checksRef + 1
                      val left = sliceRange (0, i)
                      val right = sliceRange (i, nChars)
                    in
                      if checkSuggestible (d, left) andalso checkSuggestible (d, right) then
                        let val joined = applyConv (#oconv aff, left ^ " " ^ right)
                        in
                          if not (StringTable.member (seen, joined)) then
                            (StringTable.insert (seen, joined, ());
                             outRev := joined :: !outRev;
                             countRef := !countRef + 1)
                          else ()
                        end
                      else ();
                      trySplit (i + 1)
                    end
              in
                trySplit 1
              end

          (* Stage 7: TRY character substitutions and insertions *)
          val tryList =
            if not (null (#tryChars aff)) then #tryChars aff
            else ["e","t","a","o","i","n","s","h","r","d","l","c","u","m","w","f","g","y","p","b","v","k","j","x","q","z"]
          val () =
            if not (canWork ()) orelse nChars > maxPermLen then ()
            else
              let
                fun tryReplace i =
                  if i >= nChars orelse not (canWork ()) then ()
                  else
                    let
                      val ch = Vector.sub (chars, i)
                      val left = sliceBefore i
                      val right = sliceFrom (i + 1)
                    in
                      List.app (fn t =>
                        if t <> ch andalso canWork () then addSug (left ^ t ^ right) else ()) tryList;
                      tryReplace (i + 1)
                    end
                fun tryInsert i =
                  if i > nChars orelse not (canWork ()) then ()
                  else
                    let
                      val left = sliceBefore i
                      val right = sliceFrom i
                    in
                      List.app (fn t =>
                        if canWork () then addSug (left ^ t ^ right) else ()) tryList;
                      tryInsert (i + 1)
                    end
              in
                tryReplace 0;
                tryInsert 0
              end

          (* Stage 8: N-gram / edit-distance / PHONE fallback if still short of suggestions *)
          val () =
            if !countRef >= Int.min (cap, 3) orelse #maxNgramSugs aff = 0 orelse nChars > maxPermLen then ()
            else
              let
                val wLower = CaseFold.toLowerString w
                val wPhone = if null (#phones aff) then "" else phoneEncode (#phones aff, w)
                val maxEd = Int.max (2, Int.min (4, nChars div 2 + 1))
                val cands : (real * string) list ref = ref []
                val baseVec = #baseWords d
                val nBase = Vector.length baseVec
                val maxScan = Int.min (nBase, 100000)
                val ngramChecks = ref 0
                val maxNgramChecks = 4096
                fun scoreWord (cand : string) : unit =
                  if !ngramChecks >= maxNgramChecks then ()
                  else
                    let
                      val clen = String.size cand
                    in
                      if Int.abs (clen - wBytes) > (maxEd + 2) * 4 then ()
                      else
                        let val cScalars = scalarCount cand
                        in
                          if Int.abs (cScalars - nChars) > maxEd + 2 then ()
                          else if not (checkSuggestible (d, cand)) then ()
                          else
                            let
                              val _ = ngramChecks := !ngramChecks + 1
                              val candLower = CaseFold.toLowerString cand
                              val d1 = NlpSimilarity.damerauLevenshtein (wLower, candLower)
                            in
                              if d1 <= maxEd then
                                let
                                  val ng = NlpSimilarity.ngramJaccard 2 (wLower, candLower)
                                  val phBonus =
                                    if wPhone <> "" andalso phoneEncode (#phones aff, cand) = wPhone then 1.5
                                    else 0.0
                                  val sc = Real.fromInt d1 - ng - phBonus
                                in
                                  cands := (sc, cand) :: !cands
                                end
                              else ()
                            end
                        end
                    end
                fun scanBase i =
                  if i >= maxScan orelse !ngramChecks >= maxNgramChecks then ()
                  else (scoreWord (Vector.sub (baseVec, i)); scanBase (i + 1))
              in
                scanBase 0;
                List.app scoreWord (#extraWords d);
                let
                  val sorted = ListSort.sort (fn ((s1, w1), (s2, w2)) =>
                    case Real.compare (s1, s2) of
                      EQUAL => String.compare (w1, w2)
                    | ord => ord) (!cands)
                  val ngramAdded = ref 0
                  val ngramCap = #maxNgramSugs aff
                in
                  List.app (fn (_, cand) =>
                    if !ngramAdded < ngramCap andalso not (full ()) then
                      let val prevCount = !countRef
                      in
                        checksRef := 0;
                        addSug cand;
                        if !countRef > prevCount then ngramAdded := !ngramAdded + 1 else ()
                      end
                    else ()) sorted
                end
              end
        in
          List.rev (!outRev)
        end
    end
end
