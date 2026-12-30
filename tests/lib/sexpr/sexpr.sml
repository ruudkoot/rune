(* libraries: test/unit collections source pretty *)
(* Black-box acceptance tests for lib/sexpr (SEXPR): parsing, dialects,
   spanned ASTs, formatting, lossless IEEE-754 reals, integer edge cases, and
   DoS depth/node/string resource limits.
   100% 6-host SML '97 portable (pure ASCII). *)
structure SexprTest =
struct
  val check = Expect.that

  fun raisesParseError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Sexpr.ParseError _ => true

  fun withBuf (f : CharBuf.t -> unit) : string =
    let
      val b = CharBuf.new 64
      val () = f b
    in
      CharBuf.toString b
    end

  fun mkBigInt (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME n => n
    | NONE => raise Fail ("bad IntInf: " ^ s)

  fun testDefaultConfigAndParsing () =
    let
      val cfg = Sexpr.defaultConfig
      val e1 = Sexpr.parse "foo"
      val e2 = Sexpr.parse "\"hello world\""
      val e3 = Sexpr.parse "()"
      val e4 = Sexpr.parse "  ; leading comment\n  (add 1 \"two\" (nested -42 +inf.0)) ; trailing\n"
      val all0 = Sexpr.parseAll ""
      val allComment = Sexpr.parseAll "  ; just a comment\n  \t "
      val all3 = Sexpr.parseAll "a (b c) \"d\"\n"
    in
      check ("defaultConfig defaults",
        #lineComment cfg = SOME #";"
        andalso #blockComment cfg = NONE
        andalso not (#allowBrackets cfg)
        andalso #maxDepth cfg > 0
        andalso #maxNodes cfg > 0
        andalso #maxStringBytes cfg > 0);
      check ("parse atom, string, empty list",
        e1 = Sexpr.Atom "foo"
        andalso e2 = Sexpr.Str "hello world"
        andalso e3 = Sexpr.List []);
      check ("parse nested list with comments and whitespace",
        e4 = Sexpr.List [
          Sexpr.Atom "add",
          Sexpr.Atom "1",
          Sexpr.Str "two",
          Sexpr.List [Sexpr.Atom "nested", Sexpr.Atom "-42", Sexpr.Atom "+inf.0"]
        ]);
      check ("parseAll empty and multi-form inputs",
        all0 = []
        andalso allComment = []
        andalso all3 = [
          Sexpr.Atom "a",
          Sexpr.List [Sexpr.Atom "b", Sexpr.Atom "c"],
          Sexpr.Str "d"
        ]);
      check ("parse rejects empty, trailing, unclosed, stray paren, unterminated str",
        raisesParseError (fn () => Sexpr.parse "")
        andalso raisesParseError (fn () => Sexpr.parse "; only comment\n")
        andalso raisesParseError (fn () => Sexpr.parse "a b")
        andalso raisesParseError (fn () => Sexpr.parse "(a) b")
        andalso raisesParseError (fn () => Sexpr.parse "(a (b)")
        andalso raisesParseError (fn () => Sexpr.parse ")")
        andalso raisesParseError (fn () => Sexpr.parse "(a))")
        andalso raisesParseError (fn () => Sexpr.parse "\"unterminated"))
    end

  fun testDialectsAndComments () =
    let
      val d = Sexpr.defaultConfig
      val cfgBrackets : Sexpr.config = {
        lineComment = SOME #"#",
        blockComment = SOME ("/*", "*/"),
        allowBrackets = true,
        maxDepth = #maxDepth d,
        maxNodes = #maxNodes d,
        maxStringBytes = #maxStringBytes d
      }
      val cfgNoComments : Sexpr.config = {
        lineComment = NONE,
        blockComment = NONE,
        allowBrackets = false,
        maxDepth = #maxDepth d,
        maxNodes = #maxNodes d,
        maxStringBytes = #maxStringBytes d
      }
      val parsed = Sexpr.parseWith cfgBrackets "# head\n[let ([x 1]) /* mid */ (add x 2)]"
      val semiAtom = Sexpr.parseWith cfgNoComments ";foo"
    in
      check ("allowBrackets + # line comment + block comment",
        parsed = Sexpr.List [
          Sexpr.Atom "let",
          Sexpr.List [Sexpr.List [Sexpr.Atom "x", Sexpr.Atom "1"]],
          Sexpr.List [Sexpr.Atom "add", Sexpr.Atom "x", Sexpr.Atom "2"]
        ]);
      check ("lineComment = NONE treats semicolon as atom",
        semiAtom = Sexpr.Atom ";foo");
      check ("defaultConfig rejects brackets when allowBrackets = false",
        raisesParseError (fn () => Sexpr.parse "[a b]"));
      check ("mismatched brackets/parens rejected",
        raisesParseError (fn () => Sexpr.parseWith cfgBrackets "(a]")
        andalso raisesParseError (fn () => Sexpr.parseWith cfgBrackets "[a)"));
      check ("unterminated block comment rejected",
        raisesParseError (fn () => Sexpr.parseWith cfgBrackets "(a /* unterminated)"))
    end

  fun testSpannedAndStripSpans () =
    let
      val src = "  (alpha\n   \"beta\")"
      val sp = Sexpr.parseSpannedWith Sexpr.defaultConfig (SOME "unit.sexpr") src
      val stripped = Sexpr.stripSpans sp
      val errSpanOk =
        (ignore (Sexpr.parseSpannedWith Sexpr.defaultConfig (SOME "bad.sexpr") "(a\n  \"oops");
         false)
        handle Sexpr.ParseError (errSp, msg) =>
          #source errSp = SOME "bad.sexpr"
          andalso String.size msg > 0
          andalso #line (#startPos errSp) >= 1
    in
      case sp of
        Sexpr.SList (outerSp, [Sexpr.SAtom (aSp, "alpha"), Sexpr.SStr (bSp, "beta")]) =>
          check ("spanned positions and source name",
            #source outerSp = SOME "unit.sexpr"
            andalso #line (#startPos outerSp) = 1
            andalso #column (#startPos outerSp) = 3
            andalso #source aSp = SOME "unit.sexpr"
            andalso #line (#startPos aSp) = 1
            andalso #column (#startPos aSp) = 4
            andalso #source bSp = SOME "unit.sexpr"
            andalso #line (#startPos bSp) = 2
            andalso #column (#startPos bSp) = 4)
      | _ => check ("spanned AST shape", false);
      check ("stripSpans matches parse",
        stripped = Sexpr.parse src);
      check ("ParseError carries source span and message",
        errSpanOk)
    end

  fun testFormattingAndEscaping () =
    let
      val tree =
        Sexpr.List [
          Sexpr.Atom "fn",
          Sexpr.List [Sexpr.Atom "x", Sexpr.Atom "y"],
          Sexpr.Str "line1\nline2\t\"q\"\\b\000\027\127"
        ]
      val s = Sexpr.toString tree
      val pWide = Pretty.render 80 (Sexpr.toPretty tree)
      val pNarrow = Pretty.render 12 (Sexpr.toPretty tree)
      val ctrlSample = String.implode (List.tabulate (32, Char.chr) @ [#"\127", #"\"", #"\\", #"A"])
      val escaped = withBuf (fn b => Sexpr.pushEscapedString (b, ctrlSample))
      val roundStr = Sexpr.parse escaped
    in
      check ("toString example & roundtrip",
        Sexpr.toString (Sexpr.List [Sexpr.Atom "add", Sexpr.Atom "1"]) = "(add 1)"
        andalso Sexpr.parse s = tree);
      check ("toPretty wide & narrow roundtrip",
        Sexpr.parse pWide = tree andalso Sexpr.parse pNarrow = tree);
      check ("pushEscapedString control chars & \\xHH; roundtrip",
        String.isPrefix "\"" escaped
        andalso String.isSuffix "\"" escaped
        andalso String.isSubstring "\\x00;" escaped
        andalso String.isSubstring "\\x1b;" escaped
        andalso roundStr = Sexpr.Str ctrlSample)
    end

  fun testIntsAndLosslessReals () =
    let
      val sZero = withBuf (fn b => Sexpr.pushInt (b, 0))
      val sNeg = withBuf (fn b => Sexpr.pushInt (b, ~42))
      val minOk =
        case Int.minInt of
          NONE => true
        | SOME m =>
            let val txt = withBuf (fn b => Sexpr.pushInt (b, m))
            in
              String.isPrefix "-" txt
              andalso not (String.isSubstring "~" txt)
              andalso Int.fromString (String.map (fn #"-" => #"~" | c => c) txt) = SOME m
            end
      val bigPos = mkBigInt "1267650600228229401496703205376"
      val bigNeg = IntInf.~ bigPos
      val bigNegTxt = withBuf (fn b => Sexpr.pushIntInf (b, bigNeg))
      val bigPosTxt = withBuf (fn b => Sexpr.pushIntInf (b, bigPos))

      val negZeroTxt = withBuf (fn b => Sexpr.pushReal (b, ~0.0))
      val posInfTxt = withBuf (fn b => Sexpr.pushReal (b, Real.posInf))
      val negInfTxt = withBuf (fn b => Sexpr.pushReal (b, Real.negInf))
      val nanTxt = withBuf (fn b => Sexpr.pushReal (b, Real.posInf - Real.posInf))

      val decNegZero = Sexpr.decodeReal negZeroTxt
      val decPosInf = Sexpr.decodeReal posInfTxt
      val decNegInf = Sexpr.decodeReal negInfTxt
      val decNan = Sexpr.decodeReal nanTxt

      val finiteVals = [0.0, 1.0, ~1.0, 3.141592653589793, ~1e~12, 1e25]
      fun finiteOk r =
        let val txt = withBuf (fn b => Sexpr.pushReal (b, r))
        in
          case Sexpr.decodeReal txt of
            SOME r' => Real.== (r, r') andalso Real.signBit r = Real.signBit r'
          | NONE => false
        end
    in
      check ("pushInt 0, ~42, Int.minInt ASCII minus",
        sZero = "0" andalso sNeg = "-42" andalso minOk);
      check ("pushIntInf positive & negative arbitrary precision",
        bigPosTxt = "1267650600228229401496703205376"
        andalso bigNegTxt = "-1267650600228229401496703205376");
      check ("lossless special reals formatting",
        negZeroTxt = "-0.0"
        andalso posInfTxt = "+inf.0"
        andalso negInfTxt = "-inf.0"
        andalso nanTxt = "+nan.0");
      check ("decodeReal preserves -0.0, +inf.0, -inf.0, +nan.0",
        (case decNegZero of SOME r => Real.== (r, 0.0) andalso Real.signBit r | NONE => false)
        andalso (case decPosInf of SOME r => not (Real.isFinite r) andalso r > 0.0 andalso not (Real.signBit r) | NONE => false)
        andalso (case decNegInf of SOME r => not (Real.isFinite r) andalso r < 0.0 andalso Real.signBit r | NONE => false)
        andalso (case decNan of SOME r => Real.isNan r | NONE => false));
      check ("finite real pushReal/decodeReal lossless roundtrip",
        List.all finiteOk finiteVals);
      check ("decodeReal rejects malformed strings",
        not (Option.isSome (Sexpr.decodeReal ""))
        andalso not (Option.isSome (Sexpr.decodeReal "abc"))
        andalso not (Option.isSome (Sexpr.decodeReal "inf")))
    end

  fun testResourceLimits () =
    let
      val d = Sexpr.defaultConfig
      fun repeat (n, s) = String.concat (List.tabulate (n, fn _ => s))
      fun nested n = repeat (n, "(") ^ "x" ^ repeat (n, ")")
      val cfgDepth4 : Sexpr.config = {
        lineComment = #lineComment d,
        blockComment = #blockComment d,
        allowBrackets = #allowBrackets d,
        maxDepth = 4,
        maxNodes = #maxNodes d,
        maxStringBytes = #maxStringBytes d
      }
      val cfgNodes5 : Sexpr.config = {
        lineComment = #lineComment d,
        blockComment = #blockComment d,
        allowBrackets = #allowBrackets d,
        maxDepth = #maxDepth d,
        maxNodes = 5,
        maxStringBytes = #maxStringBytes d
      }
      val cfgStr4 : Sexpr.config = {
        lineComment = #lineComment d,
        blockComment = #blockComment d,
        allowBrackets = #allowBrackets d,
        maxDepth = #maxDepth d,
        maxNodes = #maxNodes d,
        maxStringBytes = 4
      }
      val deepBomb = nested 10000
      val wideBomb = "(" ^ repeat (500, "1 ") ^ ")"
      val strOk = Sexpr.parseWith cfgStr4 "\"abcd\""
      val strBomb = "\"" ^ repeat (100, "a") ^ "\""
    in
      check ("maxDepth enforces shallow limit & rejects 10k-deep bomb",
        Sexpr.parseWith cfgDepth4 (nested 2) = Sexpr.List [Sexpr.List [Sexpr.Atom "x"]]
        andalso raisesParseError (fn () => Sexpr.parseWith cfgDepth4 (nested 6))
        andalso raisesParseError (fn () => Sexpr.parse deepBomb));
      check ("maxNodes enforces node cap across parse & parseAll",
        Sexpr.parseWith cfgNodes5 "(a b)" = Sexpr.List [Sexpr.Atom "a", Sexpr.Atom "b"]
        andalso raisesParseError (fn () => Sexpr.parseWith cfgNodes5 "(a b c d e f)")
        andalso raisesParseError (fn () => Sexpr.parseWith cfgNodes5 wideBomb)
        andalso raisesParseError (fn () => Sexpr.parseAllWith cfgNodes5 "a b c d e f"));
      check ("maxStringBytes enforces string byte cap",
        strOk = Sexpr.Str "abcd"
        andalso raisesParseError (fn () => Sexpr.parseWith cfgStr4 "\"abcde\"")
        andalso raisesParseError (fn () => Sexpr.parseWith cfgStr4 strBomb))
    end

  fun testSingleLineLinearSpans () =
    let
      val d = Sexpr.defaultConfig
      val cfgLarge : Sexpr.config = {
        lineComment = #lineComment d,
        blockComment = #blockComment d,
        allowBrackets = #allowBrackets d,
        maxDepth = 5000,
        maxNodes = 200000,
        maxStringBytes = #maxStringBytes d
      }
      (* ~110KB single-line nested S-expression: 2500 sibling lists plus 2000 nested parens *)
      fun buildBlock () =
        let
          val b = CharBuf.new 128000
          fun pushN (n, s) =
            if n <= 0 then () else (CharBuf.pushString (b, s); pushN (n - 1, s))
        in
          CharBuf.pushString (b, "(");
          pushN (2500, "(a b c d e f g h i j k l m n o p q r s t) ");
          pushN (2000, "(");
          CharBuf.pushString (b, "leaf");
          pushN (2000, ")");
          CharBuf.pushString (b, ")");
          CharBuf.toString b
        end
      val bigLine = buildBlock ()
      val totalBytes = String.size bigLine
      val spAst = Sexpr.parseSpannedWith cfgLarge (SOME "big.sexpr") bigLine
    in
      case spAst of
        Sexpr.SList (sp, children) =>
          check ("100KB single-line nested parseSpannedWith O(N) & valid spans",
            totalBytes > 100000
            andalso List.length children = 2501
            andalso #source sp = SOME "big.sexpr"
            andalso #line (#startPos sp) = 1
            andalso #column (#startPos sp) = 1
            andalso #byteOffset (#startPos sp) = IntInf.fromInt 0
            andalso #line (#endPos sp) = 1
            andalso #column (#endPos sp) = totalBytes + 1
            andalso #byteOffset (#endPos sp) = IntInf.fromInt totalBytes)
      | _ => check ("100KB single-line AST shape", false)
    end

  fun testAuditRegressions () =
    let
      val d = Sexpr.defaultConfig
      fun repeat (n, s) = String.concat (List.tabulate (n, fn _ => s))

      (* 1. Deep nesting (20,000 levels): iterative parseWith, parseSpannedWith,
            stripSpans, toString, and toPretty construction without stack overflow *)
      val deepN = 20000
      val deepSrc = repeat (deepN, "(") ^ "\"ok\"" ^ repeat (deepN, ")")
      val cfgDeep : Sexpr.config = {
        lineComment = #lineComment d,
        blockComment = #blockComment d,
        allowBrackets = false,
        maxDepth = deepN + 16,
        maxNodes = deepN + 16,
        maxStringBytes = #maxStringBytes d
      }
      val deepAst = Sexpr.parseWith cfgDeep deepSrc
      val deepSpanned = Sexpr.parseSpannedWith cfgDeep (SOME "deep.sexpr") deepSrc
      val deepStripped = Sexpr.stripSpans deepSpanned
      val deepPrinted = Sexpr.toString deepAst
      val _ = Sexpr.toPretty deepAst

      (* 2. Shared-prefix lineComment (#) + nested blockComment (#| ... |#) *)
      val cfgHashBlock : Sexpr.config = {
        lineComment = SOME #"#",
        blockComment = SOME ("#|", "|#"),
        allowBrackets = true,
        maxDepth = #maxDepth d,
        maxNodes = #maxNodes d,
        maxStringBytes = #maxStringBytes d
      }
      val hashNested =
        Sexpr.parseWith cfgHashBlock
          "#| outer #| inner |# still outer |#\n# line comment\n(a#|mid|#b #||# c)"

      (* 3. Single-form early trailing-token rejection with accurate span *)
      val cfgSmallNodes : Sexpr.config = {
        lineComment = #lineComment d,
        blockComment = #blockComment d,
        allowBrackets = false,
        maxDepth = #maxDepth d,
        maxNodes = 2,
        maxStringBytes = #maxStringBytes d
      }
      val trailingErrOk =
        (ignore (Sexpr.parseSpannedWith cfgSmallNodes (SOME "trail.sexpr") "a\n  (1 2 3 4 5)");
         false)
        handle Sexpr.ParseError (sp, msg) =>
          #source sp = SOME "trail.sexpr"
          andalso #line (#startPos sp) = 2
          andalso #column (#startPos sp) = 3
          andalso String.isSubstring "trailing" msg

      (* 4. Boundary limits (0) and escape / decodeReal edge cases *)
      val cfgZeroDepth : Sexpr.config = {
        lineComment = #lineComment d, blockComment = NONE, allowBrackets = false,
        maxDepth = 0, maxNodes = 10, maxStringBytes = 10
      }
      val cfgZeroStr : Sexpr.config = {
        lineComment = #lineComment d, blockComment = NONE, allowBrackets = false,
        maxDepth = 10, maxNodes = 10, maxStringBytes = 0
      }
      val cfgZeroNodes : Sexpr.config = {
        lineComment = #lineComment d, blockComment = NONE, allowBrackets = false,
        maxDepth = 10, maxNodes = 0, maxStringBytes = 10
      }
      val rawCrLfStr = Sexpr.parse "\"a\r\nb\rc\""
      val hexEdges = Sexpr.parse "\"\\x00;\\xff;\""
    in
      check ("20k-deep iterative parseWith/stripSpans/toString/toPretty roundtrip",
        deepPrinted = deepSrc andalso deepStripped = deepAst);
      check ("blockComment takes precedence over shared-prefix lineComment & nests",
        hashNested = Sexpr.List [Sexpr.Atom "a", Sexpr.Atom "b", Sexpr.Atom "c"]
        andalso raisesParseError (fn () => Sexpr.parseWith cfgHashBlock "#|#|#"));
      check ("single-form rejects trailing tokens immediately at exact span",
        trailingErrOk);
      check ("zero resource limits enforced cleanly",
        Sexpr.parseWith cfgZeroDepth "atom" = Sexpr.Atom "atom"
        andalso raisesParseError (fn () => Sexpr.parseWith cfgZeroDepth "()")
        andalso Sexpr.parseWith cfgZeroStr "\"\"" = Sexpr.Str ""
        andalso raisesParseError (fn () => Sexpr.parseWith cfgZeroStr "\"a\"")
        andalso raisesParseError (fn () => Sexpr.parseWith cfgZeroNodes "a"));
      check ("raw CRLF/CR in strings & \\x00;/\\xff; hex bounds",
        rawCrLfStr = Sexpr.Str "a\r\nb\rc"
        andalso hexEdges = Sexpr.Str "\000\255"
        andalso raisesParseError (fn () => Sexpr.parse "\"\\x;\"")
        andalso raisesParseError (fn () => Sexpr.parse "\"\\x100;\""));
      check ("decodeReal underflow sign & malformed rejection",
        (case Sexpr.decodeReal "-1e-500" of
           SOME r => Real.== (r, 0.0) andalso Real.signBit r
         | NONE => false)
        andalso not (Option.isSome (Sexpr.decodeReal "1.-2"))
        andalso not (Option.isSome (Sexpr.decodeReal "1e--2"))
        andalso not (Option.isSome (Sexpr.decodeReal "~1.0")))
    end

  val tests =
    Test.describe "sexpr"
      [Test.it "default-config-and-parsing" testDefaultConfigAndParsing,
       Test.it "dialects-and-comments" testDialectsAndComments,
       Test.it "spanned-and-strip-spans" testSpannedAndStripSpans,
       Test.it "formatting-and-escaping" testFormattingAndEscaping,
       Test.it "ints-and-lossless-reals" testIntsAndLosslessReals,
       Test.it "resource-limits" testResourceLimits,
       Test.it "single-line-linear-spans" testSingleLineLinearSpans,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SexprMain = Main (struct val name = "sexpr" val tests = SexprTest.tests end)
val () = SexprMain.main ()
