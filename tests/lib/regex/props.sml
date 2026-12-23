(* libraries: test/unit test/property random *)
(* QuickCheck property tests for lib/regex (docs/plans/lib/xml-part2.md, M2):
   1. NFA fast path vs independent reference backtracking evaluator on generated
      backreference-free XPath 3.1 patterns (isMatch, findFirst with full capture
      groups, findAll, matchesZeroLength).
   2. NFA fast path vs reference backtracker on generated XSD 1.1 anchored patterns.
   3. Structural invariants of analyze, replace ("$0"), and tokenize.
   4. Literal mode (q flag) equivalence to substring matching and literal replace. *)
structure RegexPropsTests =
struct
  val check = Expect.that

  (* Independent AST & reference backtracking evaluator for backreference-free patterns *)
  datatype ref_cls =
      CChar of char
    | CDot
    | CRange of char * char
    | CSub of char * char * char * char
    | CNeg of char
    | CDigit
    | CSpace

  datatype ref_expr =
      REmpty
    | RAtom of ref_cls
    | RStart
    | REnd
    | RCap of int * ref_expr
    | RSeq of ref_expr list
    | RAlt of ref_expr * ref_expr
    | ROpt of ref_expr * bool
    | RStar of ref_expr * bool
    | RPlus of ref_expr * bool
    | RCount of ref_expr * int * int * bool

  type ref_flags = {dotAll : bool, multiLine : bool, caseInsensitive : bool}

  fun toLowerAscii c =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun eqCharCI (ci, a, b) =
    if ci then toLowerAscii a = toLowerAscii b else a = b

  fun matchClass (fl : ref_flags, cls : ref_cls, c : char) : bool =
    let val ci = #caseInsensitive fl
    in
      case cls of
        CChar x => eqCharCI (ci, x, c)
      | CDot => #dotAll fl orelse (c <> #"\n" andalso c <> #"\r")
      | CRange (lo, hi) =>
          let
            val cl = toLowerAscii c
            val x = if ci then cl else c
            val lo' = if ci then toLowerAscii lo else lo
            val hi' = if ci then toLowerAscii hi else hi
          in x >= lo' andalso x <= hi' end
      | CSub (lo1, hi1, lo2, hi2) =>
          matchClass (fl, CRange (lo1, hi1), c) andalso not (matchClass (fl, CRange (lo2, hi2), c))
      | CNeg x => not (eqCharCI (ci, x, c))
      | CDigit => c >= #"0" andalso c <= #"9"
      | CSpace => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
    end

  fun escapeChar c =
    case c of
      #"\n" => "\\n"
    | #"\r" => "\\r"
    | #"\t" => "\\t"
    | _ => str c

  fun renderCls cls =
    case cls of
      CChar c => escapeChar c
    | CDot => "."
    | CRange (lo, hi) => "[" ^ escapeChar lo ^ "-" ^ escapeChar hi ^ "]"
    | CSub (lo1, hi1, lo2, hi2) =>
        "[" ^ escapeChar lo1 ^ "-" ^ escapeChar hi1 ^ "-[" ^ escapeChar lo2 ^ "-" ^ escapeChar hi2 ^ "]]"
    | CNeg c => "[^" ^ escapeChar c ^ "]"
    | CDigit => "\\d"
    | CSpace => "\\s"

  fun renderExpr (xsdMode : bool) (e : ref_expr) : string =
    let
      fun wrapAtom sub =
        if xsdMode then "(" ^ renderExpr xsdMode sub ^ ")"
        else "(?:" ^ renderExpr xsdMode sub ^ ")"
      fun qSuf greedy = if greedy then "" else "?"
    in
      case e of
        REmpty => ""
      | RAtom cls => renderCls cls
      | RStart => "^"
      | REnd => "$"
      | RCap (_, inner) => "(" ^ renderExpr xsdMode inner ^ ")"
      | RSeq es => String.concat (List.map (fn x =>
          case x of
            RAlt _ => wrapAtom x
          | _ => renderExpr xsdMode x) es)
      | RAlt (a, b) => renderExpr xsdMode a ^ "|" ^ renderExpr xsdMode b
      | ROpt (b, g) => wrapAtom b ^ "?" ^ qSuf g
      | RStar (b, g) => wrapAtom b ^ "*" ^ qSuf g
      | RPlus (b, g) => wrapAtom b ^ "+" ^ qSuf g
      | RCount (b, lo, hi, g) =>
          wrapAtom b ^ "{" ^ Int.toString lo ^ "," ^ Int.toString hi ^ "}" ^ qSuf g
    end

  (* Assign 1-based group numbers in preorder (matching parser numbering) *)
  fun numberGroups (e : ref_expr) : ref_expr * int =
    let
      val next = ref 0
      fun go REmpty = REmpty
        | go (RAtom c) = RAtom c
        | go RStart = RStart
        | go REnd = REnd
        | go (RCap (_, inner)) =
            let
              val g = !next + 1
              val () = next := g
            in RCap (g, go inner) end
        | go (RSeq es) = RSeq (List.map go es)
        | go (RAlt (a, b)) = RAlt (go a, go b)
        | go (ROpt (b, g)) = ROpt (go b, g)
        | go (RStar (b, g)) = RStar (go b, g)
        | go (RPlus (b, g)) = RPlus (go b, g)
        | go (RCount (b, lo, hi, g)) = RCount (go b, lo, hi, g)
      val e' = go e
    in
      (e', !next)
    end

  (* Reference CPS backtracking evaluator matching leftmost-first NFA semantics *)
  fun refMatchAt (anchored : bool, fl : ref_flags, e : ref_expr, numGroups : int, s : string, startPos : int)
      : Regex.match_result option =
    let
      val n = size s
      val numSlots = 2 * (numGroups + 1)
      val initSlots = Vector.tabulate (numSlots, fn _ => ~1)
      fun setSlot (slots, k, v) =
        Vector.tabulate (numSlots, fn i => if i = k then v else Vector.sub (slots, i))

      fun eval (expr : ref_expr, pos : int, slots : int vector,
                k : int * int vector -> int vector option) : int vector option =
        case expr of
          REmpty => k (pos, slots)
        | RAtom cls =>
            if pos < n andalso matchClass (fl, cls, String.sub (s, pos)) then
              k (pos + 1, slots)
            else NONE
        | RStart =>
            if anchored then
              if pos < n andalso String.sub (s, pos) = #"^" then k (pos + 1, slots) else NONE
            else if pos = 0 orelse (#multiLine fl andalso pos > 0 andalso pos < n andalso String.sub (s, pos - 1) = #"\n") then
              k (pos, slots)
            else NONE
        | REnd =>
            if anchored then
              if pos < n andalso String.sub (s, pos) = #"$" then k (pos + 1, slots) else NONE
            else if pos = n orelse (#multiLine fl andalso pos < n andalso String.sub (s, pos) = #"\n") then
              k (pos, slots)
            else NONE
        | RCap (g, inner) =>
            let val s1 = setSlot (slots, 2 * g, pos)
            in eval (inner, pos, s1, fn (p', s2) => k (p', setSlot (s2, 2 * g + 1, p'))) end
        | RSeq [] => k (pos, slots)
        | RSeq (x :: xs) =>
            eval (x, pos, slots, fn (p', s') => eval (RSeq xs, p', s', k))
        | RAlt (a, b) =>
            (case eval (a, pos, slots, k) of
               SOME res => SOME res
             | NONE => eval (b, pos, slots, k))
        | ROpt (b, greedy) =>
            if greedy then
              (case eval (b, pos, slots, k) of
                 SOME res => SOME res
               | NONE => k (pos, slots))
            else
              (case k (pos, slots) of
                 SOME res => SOME res
               | NONE => eval (b, pos, slots, k))
        | RStar (b, greedy) =>
            let
              fun loop (p, sl) =
                if greedy then
                  (case eval (b, p, sl, fn (p', sl') => if p' = p then NONE else loop (p', sl')) of
                     SOME res => SOME res
                   | NONE => k (p, sl))
                else
                  (case k (p, sl) of
                     SOME res => SOME res
                   | NONE => eval (b, p, sl, fn (p', sl') => if p' = p then NONE else loop (p', sl')))
            in loop (pos, slots) end
        | RPlus (b, greedy) =>
            eval (b, pos, slots, fn (p', sl') =>
              if p' = pos then k (p', sl')
              else eval (RStar (b, greedy), p', sl', k))
        | RCount (b, lo, hi, greedy) =>
            let
              fun req (0, p, sl) = opt (hi - lo, p, sl)
                | req (r, p, sl) = eval (b, p, sl, fn (p', sl') => req (r - 1, p', sl'))
              and opt (0, p, sl) = k (p, sl)
                | opt (r, p, sl) =
                    if greedy then
                      (case eval (b, p, sl, fn (p', sl') => opt (r - 1, p', sl')) of
                         SOME res => SOME res
                       | NONE => k (p, sl))
                    else
                      (case k (p, sl) of
                         SOME res => SOME res
                       | NONE => eval (b, p, sl, fn (p', sl') => opt (r - 1, p', sl')))
            in req (lo, pos, slots) end

      fun runFrom sIdx =
        let
          val s0 = setSlot (initSlots, 0, sIdx)
          val done = fn (endP, sl) =>
            if anchored andalso endP <> n then NONE
            else SOME (setSlot (sl, 1, endP))
        in
          eval (e, sIdx, s0, done)
        end

      val maxStart = if anchored then startPos else n
      fun search sIdx =
        if sIdx > maxStart then NONE
        else
          case runFrom sIdx of
            SOME sl =>
              let
                val st = Vector.sub (sl, 0)
                val en = Vector.sub (sl, 1)
                val gs =
                  Vector.tabulate (numGroups, fn i =>
                    let
                      val g = i + 1
                      val gs0 = Vector.sub (sl, 2 * g)
                      val ge0 = Vector.sub (sl, 2 * g + 1)
                    in
                      if gs0 >= 0 andalso ge0 >= 0 then SOME {start = gs0, length = ge0 - gs0}
                      else NONE
                    end)
              in
                SOME {whole = {start = st, length = en - st}, groups = gs}
              end
          | NONE => search (sIdx + 1)
    in
      if anchored andalso startPos > 0 then NONE
      else search startPos
    end

  fun refFindAll (anchored, fl, e, numGroups, s) : Regex.match_result list =
    let
      val n = size s
      fun go (pos, acc) =
        if pos > n then List.rev acc
        else
          case refMatchAt (anchored, fl, e, numGroups, s, pos) of
            NONE => List.rev acc
          | SOME m =>
              let
                val st = #start (#whole m)
                val en = st + #length (#whole m)
                val acc' = m :: acc
              in
                if anchored then List.rev acc'
                else if en > st then go (en, acc')
                else if en >= n then List.rev acc'
                else go (en + 1, acc')
              end
    in go (0, []) end

  (* Generators for backreference-free patterns and inputs *)
  val litChars = Vector.fromList [#"a", #"b", #"c", #"d", #"0"]
  val inputChars = Vector.fromList [#"a", #"b", #"c", #"d", #"A", #"B", #"0", #" ", #"\n", #"\r", #"^", #"$"]

  fun genCls () : ref_cls Gen.gen =
    Gen.oneOf
      [Gen.map CChar (Gen.elements litChars),
       Gen.return CDot,
       Gen.return (CRange (#"a", #"c")),
       Gen.return (CSub (#"a", #"d", #"b", #"c")),
       Gen.map CNeg (Gen.elements (Vector.fromList [#"a", #"b"])),
       Gen.return CDigit,
       Gen.return CSpace]

  fun genExpr (xsdMode : bool, depth : int) : ref_expr Gen.gen =
    if depth <= 0 then
      Gen.oneOf
        [Gen.map RAtom (genCls ()),
         Gen.return RStart,
         Gen.return REnd,
         Gen.return REmpty]
    else
      let
        val sub = genExpr (xsdMode, depth - 1)
        val greedGen = if xsdMode then Gen.return true else Gen.bool
        val baseCases =
          [Gen.map RAtom (genCls ()),
           Gen.map (fn (a, b) => RSeq [a, b]) (Gen.pair (sub, sub)),
           Gen.map RAlt (Gen.pair (sub, sub)),
           Gen.map ROpt (Gen.pair (sub, greedGen)),
           Gen.map RStar (Gen.pair (sub, greedGen)),
           Gen.map RPlus (Gen.pair (sub, greedGen)),
           Gen.bind (Gen.intRange (0, 2)) (fn lo =>
             Gen.bind (Gen.intRange (lo, 3)) (fn hi =>
               Gen.map (fn (b, g) => RCount (b, lo, hi, g)) (Gen.pair (sub, greedGen))))]
        val cases =
          if xsdMode then baseCases
          else Gen.map (fn b => RCap (0, b)) sub :: baseCases
      in
        Gen.oneOf cases
      end

  fun genInput () : string Gen.gen =
    Gen.map String.implode (Gen.resize 9 (Gen.list (Gen.elements inputChars)))

  fun genRefFlags () : ref_flags Gen.gen =
    Gen.map (fn (s, m, i) => {dotAll = s, multiLine = m, caseInsensitive = i})
      (Gen.triple (Gen.bool, Gen.bool, Gen.bool))

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261207, tests = testsN, maxSize = 18,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun toRegexFlags (fl : ref_flags) : Regex.flags = {
    dotAll = #dotAll fl,
    multiLine = #multiLine fl,
    caseInsensitive = #caseInsensitive fl,
    ignoreWhitespace = false,
    literal = false
  }

  fun showCase (xsdMode, e, fl : ref_flags, s) =
    "pat=" ^ renderExpr xsdMode e
    ^ " flags=(s=" ^ Bool.toString (#dotAll fl)
    ^ ",m=" ^ Bool.toString (#multiLine fl)
    ^ ",i=" ^ Bool.toString (#caseInsensitive fl)
    ^ ") input=" ^ Show.string s

  (* Law 1: XPath 3.1 NFA fast path agrees identically with reference backtracker *)
  fun lawXPathNfaEquiv () =
    let
      val genCase = Gen.triple (genExpr (false, 3), genRefFlags (), genInput ())
      val arbCase : (ref_expr * ref_flags * string) Arb.arb = {
        gen = genCase,
        show = fn (e, fl, s) => showCase (false, e, fl, s),
        co = fn (e, _, s) => Co.string (renderExpr false e ^ "|" ^ s),
        eq = NONE
      }
    in
      runProp ("xpath-nfa-vs-backtracker", 300,
        Prop.forAll arbCase (fn (rawE, fl, s) =>
          let
            val (e, numG) = numberGroups rawE
            val pat = renderExpr false e
            val re = Regex.compile {dialect = Regex.XPath3_1, flags = toRegexFlags fl, maxSteps = NONE} pat
            val refFirst = refMatchAt (false, fl, e, numG, s, 0)
            val refAll = refFindAll (false, fl, e, numG, s)
            val refZero = Option.isSome (refMatchAt (false, fl, e, numG, "", 0))
            val nfaFirst = Regex.findFirst (re, s)
            val nfaAll = Regex.findAll (re, s)
          in
            Prop.holds
              (Regex.isMatch (re, s) = Option.isSome refFirst
               andalso nfaFirst = refFirst
               andalso nfaAll = refAll
               andalso Regex.matchesZeroLength re = refZero)
          end))
    end

  (* Law 2: XSD 1.1 NFA fast path agrees identically with reference anchored backtracker *)
  fun lawXsdNfaEquiv () =
    let
      val defaultFl : ref_flags = {dotAll = false, multiLine = false, caseInsensitive = false}
      val genCase = Gen.pair (genExpr (true, 3), genInput ())
      val arbCase : (ref_expr * string) Arb.arb = {
        gen = genCase,
        show = fn (e, s) => showCase (true, e, defaultFl, s),
        co = fn (e, s) => Co.string (renderExpr true e ^ "|" ^ s),
        eq = NONE
      }
    in
      runProp ("xsd-nfa-vs-backtracker", 250,
        Prop.forAll arbCase (fn (e, s) =>
          let
            val pat = renderExpr true e
            val re = Regex.compile {dialect = Regex.Xsd1_1, flags = Regex.defaultFlags, maxSteps = NONE} pat
            val refFirst = refMatchAt (true, defaultFl, e, 0, s, 0)
          in
            Prop.holds
              (Regex.isMatch (re, s) = Option.isSome refFirst
               andalso Regex.findFirst (re, s) = refFirst)
          end))
    end

  (* Law 3: analyze, replace("$0"), and tokenize reconstruction laws *)
  fun lawAnalyzeReplaceTokenize () =
    let
      val genCase = Gen.triple (genExpr (false, 2), genRefFlags (), genInput ())
      val arbCase : (ref_expr * ref_flags * string) Arb.arb = {
        gen = genCase,
        show = fn (e, fl, s) => showCase (false, e, fl, s),
        co = fn (e, _, s) => Co.string (renderExpr false e ^ "|" ^ s),
        eq = NONE
      }
      fun partText (Regex.NonMatch t) = t
        | partText (Regex.Match {text, ...}) = text
      fun interleave ([], []) = ""
        | interleave ([t], []) = t
        | interleave (t :: ts, m :: ms) = t ^ m ^ interleave (ts, ms)
        | interleave _ = "<mismatch>"
    in
      runProp ("analyze-replace-tokenize-laws", 250,
        Prop.forAll arbCase (fn (rawE, fl, s) =>
          let
            val (e, _) = numberGroups rawE
            val pat = renderExpr false e
            val re = Regex.compile {dialect = Regex.XPath3_1, flags = toRegexFlags fl, maxSteps = NONE} pat
          in
            if Regex.matchesZeroLength re then
              Prop.holds true
            else
              let
                val parts = Regex.analyze (re, s)
                val rebuiltAnalyze = String.concat (List.map partText parts)
                val rebuiltRep = Regex.replace (re, s, "$0")
                val toks = Regex.tokenize (re, s)
                val matches = Regex.findAll (re, s)
                val matchTexts = List.map (fn m => String.substring (s, #start (#whole m), #length (#whole m))) matches
                val tokOk =
                  if size s = 0 then null toks
                  else List.length toks = List.length matches + 1 andalso interleave (toks, matchTexts) = s
              in
                Prop.holds (rebuiltAnalyze = s andalso rebuiltRep = s andalso tokOk)
              end
          end))
    end

  (* Law 4: literal mode (q) matches iff String.isSubstring and never interprets $/\ in replace *)
  fun lawLiteralMode () =
    let
      val metaChars = Vector.fromList
        [#"a", #"b", #".", #"*", #"+", #"?", #"(", #")", #"[", #"]", #"^", #"$", #"\\", #"{", #"}", #"|", #" "]
      val genStr = Gen.map String.implode (Gen.resize 6 (Gen.list (Gen.elements metaChars)))
      val arbPair : (string * string * string) Arb.arb = {
        gen = Gen.triple (genStr, genStr, genStr),
        show = fn (a, b, c) => Show.string a ^ " / " ^ Show.string b ^ " / " ^ Show.string c,
        co = fn (a, b, c) => Co.string (a ^ "|" ^ b ^ "|" ^ c),
        eq = NONE
      }
      val flQ : Regex.flags = {
        dotAll = false, multiLine = false, caseInsensitive = false,
        ignoreWhitespace = false, literal = true
      }
    in
      runProp ("literal-mode-q", 200,
        Prop.forAll arbPair (fn (needle, haystack, rep) =>
          let
            val re = Regex.compile {dialect = Regex.XPath3_1, flags = flQ, maxSteps = NONE} needle
            val matched = Regex.isMatch (re, haystack)
            val expected = String.isSubstring needle haystack
            val repOk =
              if size needle = 0 then Regex.matchesZeroLength re
              else
                let val _ = Regex.replace (re, haystack, rep)
                in true end
          in
            Prop.holds (matched = expected andalso repOk)
          end))
    end

  (* Law 5: Backtracking VM on ^(P)\1$ matches s^s iff NFA on ^(?:P)$ matches s
     (using anchor-free patterns P with no internal capturing groups) *)
  fun lawBackrefDoubling () =
    let
      fun genNoAnchor depth =
        if depth <= 0 then
          Gen.oneOf [Gen.map RAtom (genCls ()), Gen.return REmpty]
        else
          let val sub = genNoAnchor (depth - 1)
          in
            Gen.oneOf
              [Gen.map RAtom (genCls ()),
               Gen.map (fn (a, b) => RSeq [a, b]) (Gen.pair (sub, sub)),
               Gen.map RAlt (Gen.pair (sub, sub)),
               Gen.map ROpt (Gen.pair (sub, Gen.bool)),
               Gen.map RStar (Gen.pair (sub, Gen.bool)),
               Gen.map RPlus (Gen.pair (sub, Gen.bool))]
          end
      val genShortInput = Gen.map String.implode (Gen.resize 5 (Gen.list (Gen.elements inputChars)))
      val arbCase : (ref_expr * ref_flags * string) Arb.arb = {
        gen = Gen.triple (genNoAnchor 2, genRefFlags (), genShortInput),
        show = fn (e, fl, s) => showCase (false, e, fl, s),
        co = fn (e, _, s) => Co.string (renderExpr false e ^ "|" ^ s),
        eq = NONE
      }
    in
      runProp ("backref-doubling-vs-nfa", 200,
        Prop.forAll arbCase (fn (e, fl, s) =>
          let
            val inner = renderExpr false e
            val fl' : Regex.flags = {
              dotAll = #dotAll fl,
              multiLine = false,
              caseInsensitive = #caseInsensitive fl,
              ignoreWhitespace = false,
              literal = false
            }
            val reNfa = Regex.compile {dialect = Regex.XPath3_1, flags = fl', maxSteps = NONE} ("^(?:" ^ inner ^ ")$")
            val reBackref = Regex.compile {dialect = Regex.XPath3_1, flags = fl', maxSteps = NONE} ("^(" ^ inner ^ ")\\1$")
            val nfaMatchesS = Regex.isMatch (reNfa, s)
            val backrefMatchesSS = Regex.isMatch (reBackref, s ^ s)
            val reSep = Regex.compile {dialect = Regex.XPath3_1, flags = fl', maxSteps = NONE} ("^(" ^ inner ^ ")#\\1$")
            val sepMatches = Regex.isMatch (reSep, s ^ "#" ^ s)
          in
            Prop.holds ((not nfaMatchesS orelse backrefMatchesSS) andalso (sepMatches = nfaMatchesS))
          end))
    end

  (* PcreLite independent reference AST & evaluator *)
  datatype p_qmode = PG | PR | PP

  datatype p_expr =
      PEmpty
    | PChar of char
    | PWord
    | PDot
    | PStart
    | PEnd
    | PInputStart
    | PInputEnd
    | PInputEndOptNL
    | PWordB of bool
    | PScope of ref_flags * p_expr
    | PCap of int * p_expr
    | PSeq of p_expr list
    | PAlt of p_expr * p_expr
    | POpt of p_expr * p_qmode
    | PStar of p_expr * p_qmode
    | PPlus of p_expr * p_qmode
    | PAtomic of p_expr
    | PLookahead of bool * p_expr
    | PLookbehindChar of bool * char

  fun isAscWord c =
    (c >= #"a" andalso c <= #"z")
    orelse (c >= #"A" andalso c <= #"Z")
    orelse (c >= #"0" andalso c <= #"9")
    orelse c = #"_"

  fun renderPScope (fl : ref_flags) : string =
    let
      val pos =
        (if #caseInsensitive fl then "i" else "")
        ^ (if #multiLine fl then "m" else "")
        ^ (if #dotAll fl then "s" else "")
      val neg =
        (if #caseInsensitive fl then "" else "i")
        ^ (if #multiLine fl then "" else "m")
        ^ (if #dotAll fl then "" else "s")
    in
      pos ^ (if neg = "" then "" else "-" ^ neg)
    end

  fun renderPExpr (e : p_expr) : string =
    let
      fun wrap sub = "(?:" ^ renderPExpr sub ^ ")"
      fun qSuf PG = ""
        | qSuf PR = "?"
        | qSuf PP = "+"
    in
      case e of
        PEmpty => ""
      | PChar c => escapeChar c
      | PWord => "\\w"
      | PDot => "."
      | PStart => "^"
      | PEnd => "$"
      | PInputStart => "\\A"
      | PInputEnd => "\\z"
      | PInputEndOptNL => "\\Z"
      | PWordB true => "\\b"
      | PWordB false => "\\B"
      | PScope (fl, inner) => "(?" ^ renderPScope fl ^ ":" ^ renderPExpr inner ^ ")"
      | PCap (_, inner) => "(" ^ renderPExpr inner ^ ")"
      | PSeq es => String.concat (List.map (fn x =>
          case x of PAlt _ => wrap x | _ => renderPExpr x) es)
      | PAlt (a, b) => renderPExpr a ^ "|" ^ renderPExpr b
      | POpt (b, m) => wrap b ^ "?" ^ qSuf m
      | PStar (b, m) => wrap b ^ "*" ^ qSuf m
      | PPlus (b, m) => wrap b ^ "+" ^ qSuf m
      | PAtomic inner => "(?>" ^ renderPExpr inner ^ ")"
      | PLookahead (true, inner) => "(?=" ^ renderPExpr inner ^ ")"
      | PLookahead (false, inner) => "(?!" ^ renderPExpr inner ^ ")"
      | PLookbehindChar (true, c) => "(?<=" ^ escapeChar c ^ ")"
      | PLookbehindChar (false, c) => "(?<!" ^ escapeChar c ^ ")"
    end

  fun numberPGroups (e : p_expr) : p_expr * int =
    let
      val next = ref 0
      fun go PEmpty = PEmpty
        | go (PChar c) = PChar c
        | go PWord = PWord
        | go PDot = PDot
        | go PStart = PStart
        | go PEnd = PEnd
        | go PInputStart = PInputStart
        | go PInputEnd = PInputEnd
        | go PInputEndOptNL = PInputEndOptNL
        | go (PWordB b) = PWordB b
        | go (PScope (fl, inner)) = PScope (fl, go inner)
        | go (PCap (_, inner)) =
            let val g = !next + 1 val () = next := g
            in PCap (g, go inner) end
        | go (PSeq es) = PSeq (List.map go es)
        | go (PAlt (a, b)) = PAlt (go a, go b)
        | go (POpt (b, m)) = POpt (go b, m)
        | go (PStar (b, m)) = PStar (go b, m)
        | go (PPlus (b, m)) = PPlus (go b, m)
        | go (PAtomic inner) = PAtomic (go inner)
        | go (PLookahead (p, inner)) = PLookahead (p, go inner)
        | go (PLookbehindChar (p, c)) = PLookbehindChar (p, c)
      val e' = go e
    in (e', !next) end

  fun refPMatchAt (fl0 : ref_flags, e : p_expr, numGroups : int, s : string, startPos : int)
      : Regex.match_result option =
    let
      val n = size s
      val numSlots = 2 * (numGroups + 1)
      val initSlots = Vector.tabulate (numSlots, fn _ => ~1)
      fun setSlot (slots, k, v) =
        Vector.tabulate (numSlots, fn i => if i = k then v else Vector.sub (slots, i))

      fun eval (fl : ref_flags, expr : p_expr, pos : int, slots : int vector,
                k : int * int vector -> int vector option) : int vector option =
        case expr of
          PEmpty => k (pos, slots)
        | PChar x =>
            if pos < n andalso eqCharCI (#caseInsensitive fl, x, String.sub (s, pos)) then
              k (pos + 1, slots)
            else NONE
        | PWord =>
            if pos < n andalso isAscWord (String.sub (s, pos)) then k (pos + 1, slots)
            else NONE
        | PDot =>
            if pos < n andalso (#dotAll fl orelse (String.sub (s, pos) <> #"\n" andalso String.sub (s, pos) <> #"\r")) then
              k (pos + 1, slots)
            else NONE
        | PStart =>
            if pos = 0 orelse (#multiLine fl andalso pos > 0 andalso pos < n andalso String.sub (s, pos - 1) = #"\n") then
              k (pos, slots)
            else NONE
        | PEnd =>
            if pos = n orelse (#multiLine fl andalso pos < n andalso String.sub (s, pos) = #"\n") then
              k (pos, slots)
            else NONE
        | PInputStart =>
            if pos = 0 then k (pos, slots) else NONE
        | PInputEnd =>
            if pos = n then k (pos, slots) else NONE
        | PInputEndOptNL =>
            if pos = n orelse (pos = n - 1 andalso String.sub (s, pos) = #"\n") then
              k (pos, slots)
            else NONE
        | PWordB positive =>
            let
              val prevW = pos > 0 andalso isAscWord (String.sub (s, pos - 1))
              val currW = pos < n andalso isAscWord (String.sub (s, pos))
            in
              if (if positive then prevW <> currW else prevW = currW) then k (pos, slots)
              else NONE
            end
        | PScope (fl', inner) => eval (fl', inner, pos, slots, k)
        | PCap (g, inner) =>
            let val s1 = setSlot (slots, 2 * g, pos)
            in eval (fl, inner, pos, s1, fn (p', s2) => k (p', setSlot (s2, 2 * g + 1, p'))) end
        | PSeq [] => k (pos, slots)
        | PSeq (x :: xs) =>
            eval (fl, x, pos, slots, fn (p', s') => eval (fl, PSeq xs, p', s', k))
        | PAlt (a, b) =>
            (case eval (fl, a, pos, slots, k) of
               SOME res => SOME res
             | NONE => eval (fl, b, pos, slots, k))
        | POpt (b, PP) =>
            let
              val committed = ref NONE
              val _ = eval (fl, POpt (b, PG), pos, slots, fn (p', sl') =>
                (committed := SOME (p', sl'); SOME sl'))
            in
              case !committed of
                NONE => NONE
              | SOME (p', sl') => k (p', sl')
            end
        | POpt (b, m) =>
            if m = PG then
              (case eval (fl, b, pos, slots, k) of
                 SOME res => SOME res
               | NONE => k (pos, slots))
            else
              (case k (pos, slots) of
                 SOME res => SOME res
               | NONE => eval (fl, b, pos, slots, k))
        | PStar (b, PP) =>
            let
              val committed = ref NONE
              val _ = eval (fl, PStar (b, PG), pos, slots, fn (p', sl') =>
                (committed := SOME (p', sl'); SOME sl'))
            in
              case !committed of
                NONE => NONE
              | SOME (p', sl') => k (p', sl')
            end
        | PStar (b, m) =>
            let
              fun loop (p, sl) =
                if m = PG then
                  (case eval (fl, b, p, sl, fn (p', sl') => if p' = p then NONE else loop (p', sl')) of
                     SOME res => SOME res
                   | NONE => k (p, sl))
                else
                  (case k (p, sl) of
                     SOME res => SOME res
                   | NONE => eval (fl, b, p, sl, fn (p', sl') => if p' = p then NONE else loop (p', sl')))
            in loop (pos, slots) end
        | PPlus (b, PP) =>
            let
              val committed = ref NONE
              val _ = eval (fl, PPlus (b, PG), pos, slots, fn (p', sl') =>
                (committed := SOME (p', sl'); SOME sl'))
            in
              case !committed of
                NONE => NONE
              | SOME (p', sl') => k (p', sl')
            end
        | PPlus (b, m) =>
            eval (fl, b, pos, slots, fn (p', sl') =>
              if p' = pos then k (p', sl')
              else eval (fl, PStar (b, m), p', sl', k))
        | PAtomic inner =>
            let
              val committed = ref NONE
              val _ = eval (fl, inner, pos, slots, fn (p', sl') =>
                (committed := SOME (p', sl'); SOME sl'))
            in
              case !committed of
                NONE => NONE
              | SOME (p', sl') => k (p', sl')
            end
        | PLookahead (positive, inner) =>
            let
              val matched = ref NONE
              val _ = eval (fl, inner, pos, slots, fn (_, sl') =>
                (matched := SOME sl'; SOME sl'))
            in
              if positive then
                case !matched of
                  NONE => NONE
                | SOME sl' => k (pos, sl')
              else
                case !matched of
                  SOME _ => NONE
                | NONE => k (pos, slots)
            end
        | PLookbehindChar (positive, ch) =>
            let
              val ok = pos >= 1 andalso eqCharCI (#caseInsensitive fl, ch, String.sub (s, pos - 1))
            in
              if ok = positive then k (pos, slots) else NONE
            end

      fun search sIdx =
        if sIdx > n then NONE
        else
          let
            val s0 = setSlot (initSlots, 0, sIdx)
          in
            case eval (fl0, e, sIdx, s0, fn (endP, sl) => SOME (setSlot (sl, 1, endP))) of
              SOME sl =>
                let
                  val st = Vector.sub (sl, 0)
                  val en = Vector.sub (sl, 1)
                  val gs =
                    Vector.tabulate (numGroups, fn i =>
                      let
                        val g = i + 1
                        val gs0 = Vector.sub (sl, 2 * g)
                        val ge0 = Vector.sub (sl, 2 * g + 1)
                      in
                        if gs0 >= 0 andalso ge0 >= 0 then SOME {start = gs0, length = ge0 - gs0}
                        else NONE
                      end)
                in
                  SOME {whole = {start = st, length = en - st}, groups = gs}
                end
            | NONE => search (sIdx + 1)
          end
    in
      search startPos
    end

  fun refPFindAll (fl, e, numGroups, s) : Regex.match_result list =
    let
      val n = size s
      fun go (pos, acc) =
        if pos > n then List.rev acc
        else
          case refPMatchAt (fl, e, numGroups, s, pos) of
            NONE => List.rev acc
          | SOME m =>
              let
                val st = #start (#whole m)
                val en = st + #length (#whole m)
                val acc' = m :: acc
              in
                if en > st then go (en, acc')
                else if en >= n then List.rev acc'
                else go (en + 1, acc')
              end
    in go (0, []) end

  val pcreChars = Vector.fromList [#"a", #"b", #"c", #"A", #"0", #"_", #" ", #"\n", #"-"]

  fun genPInput () : string Gen.gen =
    Gen.map String.implode (Gen.resize 8 (Gen.list (Gen.elements pcreChars)))

  fun genPNfaExpr (depth : int) : p_expr Gen.gen =
    let
      val baseAtoms =
        Gen.oneOf
          [Gen.map PChar (Gen.elements (Vector.fromList [#"a", #"b", #"0", #"_"])),
           Gen.return PWord,
           Gen.return PDot,
           Gen.return PStart,
           Gen.return PEnd,
           Gen.return PInputStart,
           Gen.return PInputEnd,
           Gen.return PInputEndOptNL,
           Gen.map PWordB Gen.bool,
           Gen.return PEmpty]
    in
      if depth <= 0 then baseAtoms
      else
        let
          val sub = genPNfaExpr (depth - 1)
          val mGen = Gen.map (fn g => if g then PG else PR) Gen.bool
        in
          Gen.oneOf
            [baseAtoms,
             Gen.map (fn (a, b) => PSeq [a, b]) (Gen.pair (sub, sub)),
             Gen.map PAlt (Gen.pair (sub, sub)),
             Gen.map POpt (Gen.pair (sub, mGen)),
             Gen.map PStar (Gen.pair (sub, mGen)),
             Gen.map PPlus (Gen.pair (sub, mGen)),
             Gen.map (fn b => PCap (0, b)) sub,
             Gen.map PScope (Gen.pair (genRefFlags (), sub))]
        end
    end

  fun genPVmExpr (depth : int) : p_expr Gen.gen =
    let
      val qGen = Gen.elements (Vector.fromList [PG, PR, PP])
      val lookbehindGen = Gen.map PLookbehindChar (Gen.pair (Gen.bool, Gen.elements (Vector.fromList [#"a", #"b"])))
      val baseAtoms =
        Gen.oneOf
          [Gen.map PChar (Gen.elements (Vector.fromList [#"a", #"b", #"0", #"_"])),
           Gen.return PWord,
           Gen.return PDot,
           Gen.map PWordB Gen.bool,
           lookbehindGen]
    in
      if depth <= 0 then baseAtoms
      else
        let val sub = genPVmExpr (depth - 1)
        in
          Gen.oneOf
            [baseAtoms,
             Gen.map (fn (a, b) => PSeq [a, b]) (Gen.pair (sub, sub)),
             Gen.map PAlt (Gen.pair (sub, sub)),
             Gen.map POpt (Gen.pair (sub, qGen)),
             Gen.map PStar (Gen.pair (sub, qGen)),
             Gen.map PPlus (Gen.pair (sub, qGen)),
             Gen.map (fn b => PCap (0, b)) sub,
             Gen.map PAtomic sub,
             Gen.map PLookahead (Gen.pair (Gen.bool, sub)),
             Gen.map PScope (Gen.pair (genRefFlags (), sub))]
        end
    end

  (* Law 6: PcreLite linear NFA matches reference evaluator *)
  fun lawPcreNfaEquiv () =
    let
      val arbCase : (p_expr * ref_flags * string) Arb.arb = {
        gen = Gen.triple (genPNfaExpr 2, genRefFlags (), genPInput ()),
        show = fn (e, fl, s) =>
          "pat=" ^ renderPExpr e ^ " flags=(" ^ renderPScope fl ^ ") input=" ^ Show.string s,
        co = fn (e, _, s) => Co.string (renderPExpr e ^ "|" ^ s),
        eq = NONE
      }
    in
      runProp ("pcre-nfa-vs-reference", 250,
        Prop.forAll arbCase (fn (rawE, fl, s) =>
          let
            val (e, numG) = numberPGroups rawE
            val pat = renderPExpr e
            val re = Regex.compile {dialect = Regex.PcreLite, flags = toRegexFlags fl, maxSteps = NONE} pat
            val refFirst = refPMatchAt (fl, e, numG, s, 0)
            val refAll = refPFindAll (fl, e, numG, s)
            val refZero = Option.isSome (refPMatchAt (fl, e, numG, "", 0))
          in
            Prop.holds
              (Regex.isMatch (re, s) = Option.isSome refFirst
               andalso Regex.findFirst (re, s) = refFirst
               andalso Regex.findAll (re, s) = refAll
               andalso Regex.matchesZeroLength re = refZero)
          end))
    end

  (* Law 7: PcreLite VM (possessive, atomic, lookahead, lookbehind) matches reference evaluator *)
  fun lawPcreVmEquiv () =
    let
      val arbCase : (p_expr * ref_flags * string) Arb.arb = {
        gen = Gen.triple (genPVmExpr 2, genRefFlags (), genPInput ()),
        show = fn (e, fl, s) =>
          "pat=" ^ renderPExpr e ^ " flags=(" ^ renderPScope fl ^ ") input=" ^ Show.string s,
        co = fn (e, _, s) => Co.string (renderPExpr e ^ "|" ^ s),
        eq = NONE
      }
    in
      runProp ("pcre-vm-vs-reference", 250,
        Prop.forAll arbCase (fn (rawE, fl, s) =>
          let
            val (e, numG) = numberPGroups rawE
            val pat = renderPExpr e
            val re = Regex.compile {dialect = Regex.PcreLite, flags = toRegexFlags fl, maxSteps = NONE} pat
            val refFirst = refPMatchAt (fl, e, numG, s, 0)
            val refAll = refPFindAll (fl, e, numG, s)
          in
            Prop.holds
              (Regex.isMatch (re, s) = Option.isSome refFirst
               andalso Regex.findFirst (re, s) = refFirst
               andalso Regex.findAll (re, s) = refAll)
          end))
    end

  (* Law 8: findFrom preserves lookbehind context at every valid byte offset *)
  fun lawPcreFindFrom () =
    let
      val arbCase : (p_expr * string * int) Arb.arb = {
        gen = Gen.bind (genPInput ()) (fn s =>
          Gen.triple (genPVmExpr 2, Gen.return s, Gen.intRange (0, size s))),
        show = fn (e, s, off) =>
          "pat=" ^ renderPExpr e ^ " off=" ^ Int.toString off ^ " input=" ^ Show.string s,
        co = fn (e, s, off) => Co.string (renderPExpr e ^ "|" ^ s ^ "|" ^ Int.toString off),
        eq = NONE
      }
      val fl0 : ref_flags = {dotAll = false, multiLine = false, caseInsensitive = false}
    in
      runProp ("pcre-findFrom-consistency", 200,
        Prop.forAll arbCase (fn (rawE, s, off) =>
          let
            val (e, numG) = numberPGroups rawE
            val pat = renderPExpr e
            val re = Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = NONE} pat
          in
            Prop.holds (Regex.findFrom (re, s, off) = refPMatchAt (fl0, e, numG, s, off))
          end))
    end

  val tests =
    Test.describe "regex/props"
      [Test.it "xpath-nfa-vs-backtracker" lawXPathNfaEquiv,
       Test.it "xsd-nfa-vs-backtracker" lawXsdNfaEquiv,
       Test.it "analyze-replace-tokenize-laws" lawAnalyzeReplaceTokenize,
       Test.it "literal-mode-q" lawLiteralMode,
       Test.it "backref-doubling-vs-nfa" lawBackrefDoubling,
       Test.it "pcre-nfa-vs-reference" lawPcreNfaEquiv,
       Test.it "pcre-vm-vs-reference" lawPcreVmEquiv,
       Test.it "pcre-findFrom-consistency" lawPcreFindFrom]
end

structure RegexPropsTestsMain = Main (struct val name = "regex/props" val tests = RegexPropsTests.tests end)
val () = RegexPropsTestsMain.main ()
